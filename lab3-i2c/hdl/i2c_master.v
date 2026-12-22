// =============================================================================
//  i2c_master.v  --  верхній модуль контролера I2C Master
//  Варіант 20: протокол I2C, режим Master, мова Verilog.
//
//  Склад:
//    u_tx  (i2c_tx.v) -- дільник SCL, автомат протоколу, керування лініями;
//    u_rx  (i2c_rx.v) -- синхронізатори входів, прийом байтів і бітів ACK.
//
//  Обидві лінії шини -- двонаправлені з відкритим стоком: модуль або тягне
//  лінію в 0, або переводить вихід у високоомний стан Z. Рівень 1 дають
//  зовнішні підтягувальні резистори (на платі -- 2.2..4.7 кОм до 3.3 В;
//  у тестбенчі -- примітиви pullup).
//
//  Транзакція (одна команда cmd_go):
//    START, адреса+R/W, ACK, далі cmd_len байтів запису або читання, STOP.
//    cmd_len = 0 -- лише перевірка присутності пристрою за адресою.
//    Якщо ведений відповів NACK -- одразу STOP і прапорець nack.
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module i2c_master #(
    parameter integer CLK_HZ = 12_000_000,   // системний такт (кварц плати 12 МГц)
    parameter integer SCL_HZ = 100_000       // 100_000 -- Standard, 400_000 -- Fast mode
) (
    input  wire       clk,       // системний такт
    input  wire       rst_n,     // асинхронне скидання, активний 0
    // ---- команда
    input  wire       cmd_go,    // імпульс запуску транзакції (ігнорується, якщо busy = 1)
    input  wire [6:0] cmd_addr,  // адреса веденого
    input  wire       cmd_read,  // напрям: 0 -- запис, 1 -- читання
    input  wire [3:0] cmd_len,   // кількість байтів даних (0..15)
    // ---- дані запису
    input  wire [7:0] wr_byte,   // байт для передачі
    output wire       wr_take,   // імпульс: wr_byte забрано, виставте наступний
    // ---- дані читання
    output wire [7:0] rd_byte,   // прийнятий байт
    output wire       rd_valid,  // імпульс: rd_byte оновлено
    // ---- стан
    output wire       busy,      // 1 -- транзакція триває
    output wire       done,      // імпульс: транзакцію завершено
    output wire       nack,      // 1 -- ведений не підтвердив адресу або байт
    // ---- шина I2C
    inout  wire       scl,       // лінія тактування (відкритий стік)
    inout  wire       sda        // лінія даних (відкритий стік)
);

    wire scl_low, sda_low;           // запити "притиснути лінію"
    wire scl_s, sda_s;               // синхронізовані рівні ліній
    wire ack_bit;                    // результат слоту ACK
    wire rx_begin, rx_strobe, rx_data_bit;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [3:0] dbg_state;            // стан автомата u_tx -- лише для GTKWave
    /* verilator lint_on UNUSEDSIGNAL */

    // ---- тристабільні буфери з відкритим стоком
    assign scl = scl_low ? 1'b0 : 1'bz;
    assign sda = sda_low ? 1'b0 : 1'bz;

    i2c_tx #(
        .CLK_HZ (CLK_HZ),
        .SCL_HZ (SCL_HZ)
    ) u_tx (
        .clk        (clk),
        .rst_n      (rst_n),
        .cmd_go     (cmd_go),
        .cmd_addr   (cmd_addr),
        .cmd_read   (cmd_read),
        .cmd_len    (cmd_len),
        .wr_byte    (wr_byte),
        .wr_take    (wr_take),
        .sda_in     (sda_s),
        .scl_in     (scl_s),
        .ack_in     (ack_bit),
        .rx_begin   (rx_begin),
        .rx_strobe  (rx_strobe),
        .rx_data_bit(rx_data_bit),
        .scl_low    (scl_low),
        .sda_low    (sda_low),
        .busy       (busy),
        .done       (done),
        .nack_seen  (nack),
        .state      (dbg_state)
    );

    i2c_rx u_rx (
        .clk        (clk),
        .rst_n      (rst_n),
        .sda_pin    (sda),
        .scl_pin    (scl),
        .byte_begin (rx_begin),
        .bit_strobe (rx_strobe),
        .byte_mode  (rx_data_bit),
        .sda_sync   (sda_s),
        .scl_sync   (scl_s),
        .rx_byte    (rd_byte),
        .rx_valid   (rd_valid),
        .ack_bit    (ack_bit)
    );

endmodule

`default_nettype wire
