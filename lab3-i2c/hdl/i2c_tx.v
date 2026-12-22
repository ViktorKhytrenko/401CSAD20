// =============================================================================
//  i2c_tx.v  --  передавальна частина та керуючий автомат I2C Master
//
//  Модуль "веде" шину: формує SCL з дільника частоти, умови START / STOP,
//  видає на SDA адресу (7 біт + R/W) і байти запису, відпускає SDA у слотах
//  ACK та під час читання, а в кінці кожного прочитаного байта сам відповідає
//  ACK (ще будуть байти) або NACK (останній байт).
//
//  Виходи scl_low / sda_low -- це не рівень лінії, а "притиснути лінію до 0".
//  Логічна 1 на шині ніколи не виводиться: її дають підтягувальні резистори
//  (відкритий стік). Сам тристабільний буфер стоїть у верхньому модулі.
//
//  Часова сітка одного біта: чотири "чверті"; Q0,Q1 тривають по QL тактів
//  clk, Q2,Q3 -- по QH тактів. Низький рівень SCL трохи довший за високий
//  (LOW_PCT = 56 %), бо в Fast-mode норма tLOW >= 1.3 мкс більша за половину
//  періоду 2.5 мкс; симетричний SCL 400 кГц цю норму порушує.
//
//        чверть:   |  Q0  |  Q1  |  Q2  |  Q3  |
//        SCL       ________/~~~~~~~~~~~~~\______   (Q0,Q1 -- 0; Q2,Q3 -- 1)
//        SDA       ==X=====  новий біт  =========   (змінюється на початку Q1)
//        знімання                       ^          (кінець Q2 = середина "1")
//
//  Clock stretching: у Q2 майстер відпускає SCL, але не рахує час, доки
//  синхронізоване SCL не стане 1, -- так ведений може тримати SCL у нулі.
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module i2c_tx #(
    parameter integer CLK_HZ = 12_000_000,   // частота системного такту clk, Гц
    parameter integer SCL_HZ = 100_000,      // бажана частота SCL, Гц (верхня межа)
    parameter integer LOW_PCT = 56           // частка низького рівня SCL у періоді, %
) (
    input  wire       clk,         // системний такт
    input  wire       rst_n,       // асинхронне скидання, активний 0
    // ---- командний інтерфейс користувача
    input  wire       cmd_go,      // імпульс: почати транзакцію (приймається лише в IDLE)
    input  wire [6:0] cmd_addr,    // 7-бітна адреса веденого
    input  wire       cmd_read,    // 0 -- запис у ведений, 1 -- читання з веденого
    input  wire [3:0] cmd_len,     // кількість байтів даних 0..15 (0 -- лише перевірка адреси)
    input  wire [7:0] wr_byte,     // байт для запису; береться в момент імпульсу wr_take
    output reg        wr_take,     // 1 такт: wr_byte забрано, можна виставити наступний
    // ---- зв'язок із приймачем i2c_rx
    input  wire       sda_in,      // синхронізоване SDA
    input  wire       scl_in,      // синхронізоване SCL
    input  wire       ack_in,      // біт, знятий у слоті ACK (0 = ACK)
    output wire       rx_begin,    // імпульс: почати прийом байта
    output wire       rx_strobe,   // імпульс: зняти біт SDA (середина високого SCL)
    output wire       rx_data_bit, // 1 -- знімається біт даних, 0 -- біт ACK
    // ---- керування лініями (1 = притиснути до землі)
    output reg        scl_low,
    output reg        sda_low,
    // ---- стан
    output wire       busy,        // 1 -- транзакція триває
    output reg        done,        // 1 такт: транзакцію завершено умовою STOP
    output reg        nack_seen,   // 1 -- у транзакції отримано NACK (до наступного cmd_go)
    output reg  [3:0] state        // поточний стан автомата (для налагодження)
);

    // ---------------------------------------------------------------- дільник
    // Період SCL у тактах clk (округлення вгору: частота SCL не перевищить SCL_HZ),
    // далі -- довжини "низьких" (QL) і "високих" (QH) чвертей, теж з округленням
    // вгору. 12 МГц/100 кГц: P=120, QL=34, QH=27;  12 МГц/400 кГц: P=30, QL=9, QH=7.
    localparam integer P   = (CLK_HZ + SCL_HZ - 1) / SCL_HZ;
    localparam integer QL  = (P * LOW_PCT + 199) / 200;
    localparam integer QH  = (P * (100 - LOW_PCT) + 199) / 200;
    localparam integer QW  = (QL < 2) ? 1 : $clog2(QL);

    // ---------------------------------------------------------------- стани
    localparam [3:0] S_IDLE  = 4'd0,   // шина вільна: SCL = 1, SDA = 1
                     S_START = 4'd1,   // спад SDA при SCL = 1
                     S_ADDR  = 4'd2,   // 7 біт адреси + R/W
                     S_AACK  = 4'd3,   // ведений підтверджує адресу
                     S_WRITE = 4'd4,   // 8 біт даних від майстра
                     S_WACK  = 4'd5,   // ведений підтверджує байт
                     S_READ  = 4'd6,   // 8 біт даних від веденого
                     S_MACK  = 4'd7,   // майстер відповідає ACK / NACK
                     S_STOP  = 4'd8;   // зростання SDA при SCL = 1

    reg [QW-1:0] qcnt;     // лічильник тактів усередині чверті (0 .. QL-1)
    reg  [1:0]   quarter;  // номер чверті Q0..Q3
    reg  [7:0]   shreg;    // байт, що виводиться (старший біт -- на лінії)
    reg  [2:0]   bitn;     // номер біта в байті 0..7
    reg  [3:0]   left;     // скільки байтів даних ще лишилось
    reg          rd_mode;  // зафіксований напрям поточної транзакції

    // стан, у якому майстер щойно відпустив SCL і має дочекатися його "1"
    wire clocked   = (state != S_IDLE) && (state != S_START);
    wire stretch   = clocked && (quarter == 2'd2) && !scl_in;
    // перед START шина має бути вільною (обидві лінії = 1)
    wire bus_wait  = (state == S_START) && (quarter == 2'd0) && !(scl_in && sda_in);
    // START цілком триває "довгими" чвертями: 2*QL дає і tBUF, і tHD;STA із запасом
    wire long_q    = (quarter[1] == 1'b0) || (state == S_START);
    wire [QW-1:0] q_max = long_q ? QL[QW-1:0] - 1'b1 : QH[QW-1:0] - 1'b1;
    wire q_last    = (qcnt == q_max);
    wire tick      = q_last && !stretch && !bus_wait;     // кінець чверті
    wire bit_end   = tick && (quarter == 2'd3);           // кінець біта / фази

    assign busy        = (state != S_IDLE);
    assign rx_data_bit = (state == S_READ);
    assign rx_strobe   = tick && (quarter == 2'd2) &&
                         (state == S_AACK || state == S_WACK || state == S_READ);
    // прийом байта починається, коли автомат заходить у S_READ
    reg go_read;
    assign rx_begin = go_read;

    // ------------------------------------------------ лічильник чвертей
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            qcnt    <= {QW{1'b0}};
            quarter <= 2'd0;
        end else if (state == S_IDLE) begin
            qcnt    <= {QW{1'b0}};
            quarter <= 2'd0;
        end else if (stretch || bus_wait) begin
            qcnt    <= {QW{1'b0}};            // час не йде, поки лінія не відпущена
        end else if (q_last) begin
            qcnt    <= {QW{1'b0}};
            quarter <= quarter + 2'd1;        // Q3 -> Q0 переповненням
        end else begin
            qcnt    <= qcnt + 1'b1;
        end
    end

    // ------------------------------------------------ автомат станів
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            shreg     <= 8'h00;
            bitn      <= 3'd0;
            left      <= 4'd0;
            rd_mode   <= 1'b0;
            nack_seen <= 1'b0;
            done      <= 1'b0;
            wr_take   <= 1'b0;
            go_read   <= 1'b0;
        end else begin
            done    <= 1'b0;
            wr_take <= 1'b0;
            go_read <= 1'b0;
            case (state)
            S_IDLE:
                if (cmd_go) begin                 // фіксуємо команду
                    shreg     <= {cmd_addr, cmd_read};
                    rd_mode   <= cmd_read;
                    left      <= cmd_len;
                    nack_seen <= 1'b0;
                    bitn      <= 3'd0;
                    state     <= S_START;
                end
            S_START:
                if (bit_end) state <= S_ADDR;     // SDA вже 0, далі SCL опуститься
            S_ADDR, S_WRITE:
                if (bit_end) begin
                    shreg <= {shreg[6:0], 1'b0};
                    bitn  <= bitn + 3'd1;
                    if (bitn == 3'd7)
                        state <= (state == S_ADDR) ? S_AACK : S_WACK;
                end
            S_AACK, S_WACK:
                if (bit_end) begin
                    if (ack_in) begin             // NACK -> завершити транзакцію
                        nack_seen <= 1'b1;
                        state     <= S_STOP;
                    end else if (left == 4'd0) begin
                        state     <= S_STOP;      // більше нічого передавати
                    end else if (!rd_mode) begin
                        shreg   <= wr_byte;       // наступний байт запису
                        wr_take <= 1'b1;
                        left    <= left - 4'd1;
                        state   <= S_WRITE;
                    end else begin
                        left    <= left - 4'd1;   // (сюди потрапляємо лише з S_AACK)
                        go_read <= 1'b1;
                        state   <= S_READ;
                    end
                end
            S_READ:
                if (bit_end) begin
                    bitn <= bitn + 3'd1;
                    if (bitn == 3'd7) state <= S_MACK;
                end
            S_MACK:
                if (bit_end) begin
                    if (left == 4'd0) begin
                        state <= S_STOP;          // щойно відправили NACK
                    end else begin
                        left    <= left - 4'd1;
                        go_read <= 1'b1;
                        state   <= S_READ;
                    end
                end
            S_STOP:
                if (bit_end) begin
                    done  <= 1'b1;
                    state <= S_IDLE;
                end
            default:
                state <= S_IDLE;
            endcase
        end
    end

    // ------------------------------------------------ виходи на лінії
    // Реєструються, щоб на тристабільний буфер не потрапляли комбінаційні
    // "голки". Затримка в один такт clk на шині I2C непомітна.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_low <= 1'b0;
            sda_low <= 1'b0;
        end else begin
            // SCL: у бітових станах та STOP -- нуль у Q0,Q1, відпущено в Q2,Q3
            scl_low <= clocked && (quarter[1] == 1'b0);
            case (state)
            S_IDLE:  sda_low <= 1'b0;
            S_START: sda_low <= quarter[1];                 // Q2,Q3: SDA = 0
            S_ADDR, S_WRITE:
                if (quarter != 2'd0) sda_low <= ~shreg[7];  // Q0 -- тримаємо старе
            S_AACK, S_WACK, S_READ:
                if (quarter != 2'd0) sda_low <= 1'b0;       // лінією керує ведений
            S_MACK:
                if (quarter != 2'd0) sda_low <= (left != 4'd0); // ACK, якщо ще читаємо
            S_STOP:                                         // 0, потім фронт при SCL=1;
                if (bit_end)              sda_low <= 1'b0;  // відпускаємо разом з done
                else if (quarter != 2'd0) sda_low <= 1'b1;
            default: sda_low <= 1'b0;
            endcase
        end
    end

    // перевірка параметрів під час елаборації (лише симуляція)
`ifndef SYNTHESIS
    initial begin
        if (QH < 3) begin
            $display("i2c_tx: замале відношення CLK_HZ/SCL_HZ (QH=%0d < 3)", QH);
            $finish;
        end
    end
`endif

endmodule

`default_nettype wire
