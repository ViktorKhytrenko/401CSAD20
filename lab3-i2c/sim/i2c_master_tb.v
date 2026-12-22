// =============================================================================
//  i2c_master_tb.v  --  самоперевірний тестбенч для i2c_master
//
//  Оточення:
//    * такт 12 МГц і імпульс скидання;
//    * шина SCL/SDA з підтяжкою до 1 (pullup), як резистори на платі;
//    * два ведені (i2c_slave_bfm): 0x48 -- звичайний, 0x2D -- з clock stretching;
//    * монітор протоколу: START/STOP лише у відповідних станах автомата,
//      вимірювання tLOW, tHIGH, tHD;STA, tSU;STO і частоти SCL.
//  Кожна перевірка друкує рядок "ok"/"ПОМИЛКА", наприкінці -- PASS або FAIL.
//
//  Параметр SCL_HZ змінюється з командного рядка (-P), VCD -- через +vcd=файл.
// =============================================================================
`timescale 1ns / 1ps

module i2c_master_tb;

    parameter integer CLK_HZ = 12_000_000;
    parameter integer SCL_HZ = 100_000;
    localparam real   HALF   = 1.0e9 / (2.0 * CLK_HZ);    // півперіод clk, нс

    // мінімальні часові параметри шини за специфікацією NXP UM10204, нс
    localparam real T_LOW  = (SCL_HZ > 100_000) ? 1300.0 : 4700.0;
    localparam real T_HIGH = (SCL_HZ > 100_000) ?  600.0 : 4000.0;
    localparam real T_HDST = (SCL_HZ > 100_000) ?  600.0 : 4000.0;
    localparam real T_SUSP = (SCL_HZ > 100_000) ?  600.0 : 4000.0;
    localparam real T_BUF  = (SCL_HZ > 100_000) ? 1300.0 : 4700.0;

    localparam [6:0] A_SENSOR = 7'h48;   // ведений без розтягування
    localparam [6:0] A_SLOW   = 7'h2D;   // ведений з розтягуванням SCL
    localparam [6:0] A_NONE   = 7'h11;   // на шині такого пристрою немає

    // ------------------------------------------------------------ сигнали
    reg        clk = 1'b0;
    reg        rst_n = 1'b0;
    reg        cmd_go = 1'b0;
    reg  [6:0] cmd_addr = 7'h00;
    reg        cmd_read = 1'b0;
    reg  [3:0] cmd_len = 4'd0;
    wire [7:0] wr_byte;
    wire       wr_take;
    wire [7:0] rd_byte;
    wire       rd_valid;
    wire       busy, done, nack;

    tri1 scl;     // tri1 = провід із "слабкою" 1 за відсутності драйверів
    tri1 sda;
    pullup (scl); // явні підтягувальні резистори шини
    pullup (sda);

    always #(HALF) clk = ~clk;

    i2c_master #(.CLK_HZ(CLK_HZ), .SCL_HZ(SCL_HZ)) dut (
        .clk(clk), .rst_n(rst_n),
        .cmd_go(cmd_go), .cmd_addr(cmd_addr), .cmd_read(cmd_read), .cmd_len(cmd_len),
        .wr_byte(wr_byte), .wr_take(wr_take),
        .rd_byte(rd_byte), .rd_valid(rd_valid),
        .busy(busy), .done(done), .nack(nack),
        .scl(scl), .sda(sda)
    );

    i2c_slave_bfm #(.DEV_ADDR(A_SENSOR), .STRETCH_NS(0))    sensor (.scl(scl), .sda(sda));
    i2c_slave_bfm #(.DEV_ADDR(A_SLOW),   .STRETCH_NS(7000)) slowdev(.scl(scl), .sda(sda));

    // ------------------------------------------------------------ дані
    reg  [7:0] wq [0:15];      // черга байтів для запису
    integer    wi = 0;         // індекс поточного байта черги
    reg  [7:0] rq [0:15];      // прийняті байти
    integer    ri = 0;
    assign wr_byte = wq[wi];

    always @(posedge clk) begin
        if (wr_take)  wi <= wi + 1;
        if (rd_valid) begin rq[ri] <= rd_byte; ri <= ri + 1; end
    end

    // ------------------------------------------------------------ перевірки
    integer n_ok = 0, n_err = 0;

    // макрос, а не задача: так текст повідомлення (UTF-8) іде прямо в $display
`define CHECK(cond, what) \
        if (cond) begin n_ok = n_ok + 1; $display("  ok       %s", what); end \
        else begin n_err = n_err + 1; $display("  ПОМИЛКА  %s  (t=%0t)", what, $time); end

    task check_byte(input [7:0] got, input [7:0] exp, input [8*64-1:0] what);
        begin
            if (got === exp) begin
                n_ok = n_ok + 1;
                $display("  ok       %0s = 0x%02h", what, got);
            end else begin
                n_err = n_err + 1;
                $display("  ПОМИЛКА  %0s = 0x%02h, очікувалось 0x%02h", what, got, exp);
            end
        end
    endtask

    // одна транзакція: виставити команду, дати імпульс cmd_go, дочекатися done
    task i2c_cmd(input [6:0] a, input rd, input [3:0] len);
        begin
            @(negedge clk);
            wi = 0; ri = 0;
            cmd_addr = a; cmd_read = rd; cmd_len = len; cmd_go = 1'b1;
            @(negedge clk);
            cmd_go = 1'b0;
            @(posedge done);
            @(negedge clk);
        end
    endtask

    // ------------------------------------------------------------ монітор шини
    integer n_start = 0, n_stop = 0, n_bad_cond = 0;
    realtime t_scl_rise = 0, t_scl_fall = 0, t_sta = 0;
    realtime min_low = 1.0e9, min_high = 1.0e9, max_low = 0;
    realtime min_hdsta = 1.0e9, min_susto = 1.0e9, min_per = 1.0e9;
    realtime t_sto = 0, min_buf = 1.0e9;   // tBUF: від STOP до наступного START
    reg      after_start = 1'b0;
    reg      in_xfer = 1'b0;          // між START і STOP

    always @(negedge sda) if (rst_n && scl === 1'b1) begin
        n_start = n_start + 1; t_sta = $realtime; after_start = 1'b1; in_xfer = 1'b1;
        if (t_sto > 0 && $realtime - t_sto < min_buf) min_buf = $realtime - t_sto;
        if (dut.u_tx.state !== 4'd1) n_bad_cond = n_bad_cond + 1;   // лише в S_START
    end

    always @(posedge sda) if (rst_n && scl === 1'b1) begin
        n_stop = n_stop + 1; in_xfer = 1'b0; t_sto = $realtime;
        if ($realtime - t_scl_rise < min_susto) min_susto = $realtime - t_scl_rise;
        if (dut.u_tx.state !== 4'd0 && dut.u_tx.state !== 4'd8)
            n_bad_cond = n_bad_cond + 1;                             // лише при STOP
    end

    always @(negedge scl) begin
        if (after_start) begin
            if ($realtime - t_sta < min_hdsta) min_hdsta = $realtime - t_sta;
            after_start = 1'b0;
        end else if (in_xfer && $realtime - t_scl_rise < min_high)
            min_high = $realtime - t_scl_rise;
        t_scl_fall = $realtime;
    end

    always @(posedge scl) begin
        if (in_xfer && t_scl_fall > 0) begin
            if ($realtime - t_scl_fall < min_low) min_low = $realtime - t_scl_fall;
            if ($realtime - t_scl_fall > max_low) max_low = $realtime - t_scl_fall;
            if (t_scl_rise > t_sta && $realtime - t_scl_rise < min_per)
                min_per = $realtime - t_scl_rise;
        end
        t_scl_rise = $realtime;
    end

    // ------------------------------------------------------------ сценарій
    integer   takes, s0, p0;
    reg [8*64-1:0] vcd_name;

    initial begin
        if ($value$plusargs("vcd=%s", vcd_name)) begin
            $dumpfile(vcd_name);
            $dumpvars(0, i2c_master_tb);
        end
        $display("=== I2C Master: CLK = %0d Гц, SCL = %0d Гц, QL/QH = %0d/%0d тактів ===",
                 CLK_HZ, SCL_HZ, dut.u_tx.QL, dut.u_tx.QH);

        // --- 1. скидання
        repeat (5) @(posedge clk);
        #1 rst_n = 1'b1;
        repeat (5) @(posedge clk);
        $display("[1] Після скидання шина вільна");
        `CHECK(scl === 1'b1 && sda === 1'b1, "SCL = 1, SDA = 1")
        `CHECK(busy === 1'b0 && nack === 1'b0, "busy = 0, nack = 0")

        // --- 2. перевірка присутності пристроїв (cmd_len = 0)
        $display("[2] Опитування адрес");
        i2c_cmd(A_SENSOR, 1'b0, 4'd0);
        `CHECK(nack === 1'b0, "0x48 відповів ACK")
        i2c_cmd(A_NONE, 1'b0, 4'd0);
        `CHECK(nack === 1'b1, "0x11 відсутній -> NACK")
        `CHECK(scl === 1'b1 && sda === 1'b1 && busy === 1'b0, "після NACK шину звільнено (STOP)")

        // --- 3. запис чотирьох байтів: покажчик 3, дані 5A A5 3C
        $display("[3] Запис у 0x48: reg=03, 5A A5 3C");
        wq[0] = 8'h03; wq[1] = 8'h5A; wq[2] = 8'hA5; wq[3] = 8'h3C;
        i2c_cmd(A_SENSOR, 1'b0, 4'd4);
        takes = wi;
        `CHECK(nack === 1'b0, "усі байти підтверджено")
        `CHECK(takes == 4, "wr_take спрацював 4 рази")
        check_byte(sensor.regs[3], 8'h5A, "sensor.regs[3]");
        check_byte(sensor.regs[4], 8'hA5, "sensor.regs[4]");
        check_byte(sensor.regs[5], 8'h3C, "sensor.regs[5]");

        // --- 4. зворотне читання: встановити покажчик, прочитати 3 байти
        $display("[4] Читання з 0x48 від регістра 03");
        wq[0] = 8'h03;
        i2c_cmd(A_SENSOR, 1'b0, 4'd1);
        s0 = sensor.n_mack; p0 = sensor.n_mnack;
        i2c_cmd(A_SENSOR, 1'b1, 4'd3);
        `CHECK(nack === 1'b0 && ri == 3, "отримано 3 байти, rd_valid x3")
        check_byte(rq[0], 8'h5A, "rd[0]");
        check_byte(rq[1], 8'hA5, "rd[1]");
        check_byte(rq[2], 8'h3C, "rd[2]");
        `CHECK(sensor.n_mack == s0 + 2 && sensor.n_mnack == p0 + 1,
               "майстер: ACK після 1-го і 2-го байта, NACK після 3-го")

        // --- 5. продовження читання (покажчик уже 6): значення за замовчуванням
        $display("[5] Читання ще 2 байтів (автоінкремент покажчика)");
        i2c_cmd(A_SENSOR, 1'b1, 4'd2);
        check_byte(rq[0], 8'hE6, "rd[0] (reg 6)");
        check_byte(rq[1], 8'hE7, "rd[1] (reg 7)");

        // --- 6. повільний пристрій з clock stretching
        $display("[6] Запис/читання 0x2D з розтягуванням SCL (7 мкс)");
        wq[0] = 8'h00; wq[1] = 8'hC9; wq[2] = 8'h17;
        i2c_cmd(A_SLOW, 1'b0, 4'd3);
        `CHECK(nack === 1'b0, "0x2D підтвердив запис")
        check_byte(slowdev.regs[0], 8'hC9, "slowdev.regs[0]");
        check_byte(slowdev.regs[1], 8'h17, "slowdev.regs[1]");
        `CHECK(slowdev.n_stretch >= 4, "ведений розтягував SCL")
        `CHECK(max_low >= 7000.0, "майстер дочекався відпускання SCL")
        wq[0] = 8'h00;
        i2c_cmd(A_SLOW, 1'b0, 4'd1);
        i2c_cmd(A_SLOW, 1'b1, 4'd2);
        check_byte(rq[0], 8'hC9, "rd[0]");
        check_byte(rq[1], 8'h17, "rd[1]");
        `CHECK(sensor.regs[0] === 8'hE0, "інший ведений не зачеплений")

        // --- 7. читання з відсутньої адреси
        $display("[7] Читання з відсутньої адреси 0x11");
        i2c_cmd(A_NONE, 1'b1, 4'd2);
        `CHECK(nack === 1'b1 && ri == 0, "NACK, жодного rd_valid")

        // --- 8. повторний cmd_go під час транзакції ігнорується
        $display("[8] cmd_go під час busy");
        s0 = n_start;
        @(negedge clk);
        cmd_addr = A_SENSOR; cmd_read = 1'b0; cmd_len = 4'd0; cmd_go = 1'b1;
        @(negedge clk); cmd_go = 1'b0;
        repeat (200) @(negedge clk);
        cmd_go = 1'b1; @(negedge clk); cmd_go = 1'b0;     // друга, "зайва" команда
        @(posedge done);
        repeat (20 * dut.u_tx.QL) @(negedge clk);
        `CHECK(n_start == s0 + 1 && busy === 1'b0, "виконано лише одну транзакцію")

        // --- 9. часові параметри шини
        $display("[9] Часові параметри (мін. значення), нс");
        $display("     tLOW=%0.1f  tHIGH=%0.1f  tHD;STA=%0.1f  tSU;STO=%0.1f  tBUF=%0.1f  T_SCL=%0.1f",
                 min_low, min_high, min_hdsta, min_susto, min_buf, min_per);
        $display("     f_SCL(макс.) = %0.1f кГц", 1.0e6 / min_per);
        `CHECK(min_low   >= T_LOW,  "tLOW не менше норми")
        `CHECK(min_high  >= T_HIGH, "tHIGH не менше норми")
        `CHECK(min_hdsta >= T_HDST, "tHD;STA не менше норми")
        `CHECK(min_susto >= T_SUSP, "tSU;STO не менше норми")
        `CHECK(min_buf   >= T_BUF,  "tBUF не менше норми")
        `CHECK(1.0e9 / min_per <= SCL_HZ, "f_SCL не перевищує заданої")
        `CHECK(1.0e9 / min_per >= 0.85 * SCL_HZ, "f_SCL не нижча за 85% заданої")
        `CHECK(n_start == n_stop, "кількість START = кількість STOP")
        `CHECK(n_bad_cond == 0, "START/STOP лише у станах S_START/S_STOP")

        $display("------------------------------------------------------------");
        $display("Транзакцій: %0d, перевірок: %0d, помилок: %0d", n_start, n_ok + n_err, n_err);
        if (n_err == 0) $display("РЕЗУЛЬТАТ: PASS");
        else            $display("РЕЗУЛЬТАТ: FAIL");
        $finish;
    end

    // запобіжник від зависання
    initial begin
        #(100_000_000);
        $display("РЕЗУЛЬТАТ: FAIL (тайм-аут симуляції)");
        $finish;
    end

endmodule
