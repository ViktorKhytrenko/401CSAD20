// =============================================================================
//  i2c_slave_bfm.v  --  поведінкова (несинтезовна) модель веденого I2C
//
//  Модель пристрою з 16 восьмибітними регістрами, як у типових датчиків:
//    * запис:  START, ADDR+W, [покажчик регістра], [дані], [дані]..., STOP
//              перший байт -- номер регістра, решта пишуться з автоінкрементом;
//    * читання: START, ADDR+R, [дані з поточного покажчика]..., STOP
//              покажчик автоматично збільшується після кожного байта;
//    * чужа адреса -- модель мовчить, тож майстер бачить NACK (лінія = 1);
//    * STRETCH_NS > 0 -- після кожного прийнятого байта модель утримує SCL
//      у нулі вказаний час (імітація "повільного" пристрою, clock stretching).
//
//  Модель підключається до тих самих ліній, що й майстер, і також лише
//  притискає їх до 0 (відкритий стік).
// =============================================================================
`timescale 1ns / 1ps

module i2c_slave_bfm #(
    parameter [6:0] DEV_ADDR   = 7'h48,   // власна адреса пристрою
    parameter       STRETCH_NS = 0        // тривалість розтягування SCL, нс
) (
    inout wire scl,
    inout wire sda
);

    reg        pull_sda = 1'b0;    // 1 -- модель тягне SDA в 0
    reg        pull_scl = 1'b0;    // 1 -- модель тягне SCL в 0
    assign sda = pull_sda ? 1'b0 : 1'bz;
    assign scl = pull_scl ? 1'b0 : 1'bz;

    reg  [7:0] regs [0:15];        // регістровий файл пристрою
    reg  [3:0] ptr = 4'd0;         // покажчик регістра
    reg        start_flag = 1'b0;  // зафіксовано умову START
    integer    n_start = 0;        // лічильники для тестбенча
    integer    n_stop  = 0;
    integer    n_stretch = 0;
    integer    n_mack  = 0;      // скільки разів майстер відповів ACK
    integer    n_mnack = 0;      // ... і NACK (має бути на останньому байті)
    integer    k;

    initial for (k = 0; k < 16; k = k + 1) regs[k] = 8'hE0 + k[7:0];

    // ---- детектори умов шини (SDA змінюється при SCL = 1)
    always @(negedge sda)
        if (scl === 1'b1) begin
            n_start = n_start + 1;
            disable xfer;               // повторний START перериває обмін
            pull_sda   = 1'b0;
            start_flag = 1'b1;
        end

    always @(posedge sda)
        if (scl === 1'b1) begin
            n_stop = n_stop + 1;
            disable xfer;               // STOP -- кінець обміну
            pull_sda = 1'b0;
        end

    // ---- прийом байта: 8 фронтів SCL, старший біт першим
    task get_byte(output [7:0] b);
        integer i;
        begin
            for (i = 7; i >= 0; i = i - 1) begin
                @(posedge scl);
                b[i] = (sda === 1'b0) ? 1'b0 : 1'b1;
            end
        end
    endtask

    // ---- підтвердження: SDA = 0 протягом 9-го такту (+ можливе stretching)
    task give_ack;
        begin
            @(negedge scl);
            pull_sda = 1'b1;
            if (STRETCH_NS > 0) begin
                pull_scl = 1'b1;
                n_stretch = n_stretch + 1;
                #(STRETCH_NS);
                pull_scl = 1'b0;
            end
            @(posedge scl);
            @(negedge scl);
            pull_sda = 1'b0;
        end
    endtask

    // ---- видача байта; повертає біт відповіді майстра (0 = ACK)
    task put_byte(input [7:0] b, output m_ack);
        integer i;
        begin
            for (i = 7; i >= 0; i = i - 1) begin
                pull_sda = ~b[i];          // біт виставлено, поки SCL = 0
                @(posedge scl);
                @(negedge scl);
            end
            pull_sda = 1'b0;               // відпустити лінію на слот ACK
            @(posedge scl);
            m_ack = (sda === 1'b0) ? 1'b0 : 1'b1;
            if (m_ack) n_mnack = n_mnack + 1; else n_mack = n_mack + 1;
            @(negedge scl);
        end
    endtask

    reg [7:0] b;
    reg       first, m_ack;

    initial forever begin
        wait (start_flag === 1'b1);
        start_flag = 1'b0;
        begin : xfer
            get_byte(b);
            if (b[7:1] == DEV_ADDR) begin
                give_ack;
                if (b[0] == 1'b0) begin             // ведучий пише
                    first = 1'b1;
                    forever begin
                        get_byte(b);
                        give_ack;
                        if (first) ptr = b[3:0];
                        else begin regs[ptr] = b; ptr = ptr + 4'd1; end
                        first = 1'b0;
                    end
                end else begin                      // ведучий читає
                    m_ack = 1'b0;
                    while (m_ack == 1'b0) begin
                        put_byte(regs[ptr], m_ack);
                        ptr = ptr + 4'd1;
                    end
                end
            end
            // чужа адреса або NACK від майстра: чекаємо наступного START/STOP
            forever @(posedge scl);
        end
    end

endmodule
