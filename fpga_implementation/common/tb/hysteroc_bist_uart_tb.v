// =============================================================================
// hysteroc_bist_uart_tb.v : Self-checking simulation for hysteroc_bist_uart
// =============================================================================
`timescale 1ns/1ps

module hysteroc_bist_uart_tb;

    // Speed up UART baud in simulation (DIV = 10 cycles/bit)
    localparam integer CLK_HZ  = 80000000;
    localparam integer BAUD_HZ = 8000000;
    localparam integer DIV     = CLK_HZ / BAUD_HZ;

    reg        clk = 1'b0;
    reg        rst_n = 1'b0;
    reg  [3:0] sw = 4'b01_01; // load=0.30, pattern=transpose
    reg        btn_run = 1'b0;
    wire       uart_tx_out;
    wire [3:0] led;

    always #6.25 clk = ~clk; // 80 MHz

    hysteroc_bist_uart #(
        .CLK_HZ         (CLK_HZ),
        .BAUD_HZ        (BAUD_HZ),
        .WARMUP_CYCLES  (32'd100),
        .MEASURE_CYCLES (32'd500),
        .DEBOUNCE_CYCLES(4)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .sw          (sw),
        .btn_run     (btn_run),
        .uart_tx_out (uart_tx_out),
        .led         (led)
    );

    reg [8*120-1:0] line_buf;
    integer         char_cnt;
    reg [7:0]       rx_byte;
    integer         b;

    initial begin
        rst_n = 1'b0;
        repeat (5) @(posedge clk);
        rst_n = 1'b1;

        line_buf = 0;
        char_cnt = 0;

        // Receive until '\n' (0x0A)
        while (1) begin
            @(negedge uart_tx_out); // start bit
            repeat (DIV + DIV/2) @(posedge clk); // sample middle of bit 0
            for (b = 0; b < 8; b = b + 1) begin
                rx_byte[b] = uart_tx_out;
                repeat (DIV) @(posedge clk);
            end
            // stop bit check
            if (uart_tx_out !== 1'b1) begin
                $display("FAIL: UART framing error (stop bit != 1)");
                $fatal(1);
            end
            $write("%c", rx_byte);
            char_cnt = char_cnt + 1;
            if (rx_byte == 8'd10) begin
                if (char_cnt < 100 || led[3] !== 1'b0 || led[1] !== 1'b1) begin
                    $display("FAIL: char_cnt=%0d led=%b", char_cnt, led);
                    $fatal(1);
                end
                $display("*** HYSTERoC ARTY BIST UART TB PASSED (chars=%0d, led=%b) ***", char_cnt, led);
                $finish;
            end
        end
    end

    // Safety timeout
    initial begin
        #5000000;
        $display("FAIL: simulation timeout");
        $fatal(1);
    end

endmodule
