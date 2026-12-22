// =============================================================================
//  i2c_rx.v  --  приймальна частина I2C Master (варіант 20, КІ-401)
//
//  Що робить модуль:
//    1) синхронізує асинхронні лінії шини SDA і SCL з системним тактом clk
//       (два тригери поспіль на кожну лінію -- захист від метастабільності);
//    2) за стробом bit_strobe (його формує передавач у середині високого
//       рівня SCL) знімає поточне значення SDA;
//    3) у режимі прийому байта (byte_mode = 1) зсуває біти у регістр,
//       старший біт першим (MSB first), і після 8-го біта видає байт
//       rx_byte разом з однотактовим імпульсом rx_valid;
//    4) у слоті підтвердження (byte_mode = 0) просто запам'ятовує біт ACK:
//       0 -- ведений відповів ACK, 1 -- NACK (лінію ніхто не притиснув).
//
//  Модуль нічого не виводить на шину: усе керування лініями -- у i2c_tx.v.
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module i2c_rx (
    input  wire       clk,         // системний такт (усі тригери по фронту)
    input  wire       rst_n,       // асинхронне скидання, активний рівень 0
    input  wire       sda_pin,     // стан лінії SDA, як його бачить вхідний буфер
    input  wire       scl_pin,     // стан лінії SCL (потрібен для clock stretching)
    input  wire       byte_begin,  // імпульс: почати прийом нового байта (скинути лічильник)
    input  wire       bit_strobe,  // імпульс: зараз середина високого SCL -> зняти SDA
    input  wire       byte_mode,   // 1 -- біт належить байту даних, 0 -- це слот ACK
    output wire       sda_sync,    // синхронізоване SDA (для передавача / налагодження)
    output wire       scl_sync,    // синхронізоване SCL (передавач чекає на ньому stretching)
    output reg  [7:0] rx_byte,     // останній повністю прийнятий байт
    output reg        rx_valid,    // 1 такт: rx_byte щойно оновився
    output reg        ack_bit      // значення SDA у слоті ACK (0 = ACK, 1 = NACK)
);

    // ---- двоступеневі синхронізатори; після скидання лінії вважаються
    //      відпущеними (на шині підтягувальні резистори -> логічна 1)
    reg [1:0] sda_ff;
    reg [1:0] scl_ff;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sda_ff <= 2'b11;
            scl_ff <= 2'b11;
        end else begin
            sda_ff <= {sda_ff[0], sda_pin};
            scl_ff <= {scl_ff[0], scl_pin};
        end
    end

    assign sda_sync = sda_ff[1];
    assign scl_sync = scl_ff[1];

    // ---- десеріалізатор
    reg [6:0] shreg;     // зсувний регістр: нові біти заходять справа (8-й біт
                         // одразу йде в rx_byte, тому достатньо 7 розрядів)
    reg [3:0] nbits;     // скільки біт поточного байта вже знято (0..8)

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            shreg    <= 7'h00;
            nbits    <= 4'd0;
            rx_byte  <= 8'h00;
            rx_valid <= 1'b0;
            ack_bit  <= 1'b1;
        end else begin
            rx_valid <= 1'b0;                       // за замовчуванням імпульсу немає
            if (byte_begin) begin
                nbits <= 4'd0;
            end else if (bit_strobe) begin
                if (byte_mode) begin
                    shreg <= {shreg[5:0], sda_sync};
                    nbits <= nbits + 4'd1;
                    if (nbits == 4'd7) begin        // це був восьмий біт
                        rx_byte  <= {shreg[6:0], sda_sync};
                        rx_valid <= 1'b1;
                    end
                end else begin
                    ack_bit <= sda_sync;            // слот підтвердження
                end
            end
        end
    end

endmodule

`default_nettype wire
