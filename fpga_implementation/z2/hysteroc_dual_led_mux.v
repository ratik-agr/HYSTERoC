// =============================================================================
// hysteroc_dual_led_mux.v : Select active/last-run LED bank for dual PYNQ-Z2
//
// Each hysteroc_axi_lite drives:
//   led[0] = active_mode
//   led[1] = meas_done
//   led[2] = meas_en
//   led[3] = error
//
// Whenever one core enters meas_en while the other is idle, latch that core
// as the LED owner so status stays visible after the run completes.
// Verilog-2001.
// =============================================================================
module hysteroc_dual_led_mux (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [3:0] led_0,
    input  wire [3:0] led_1,
    output wire [3:0] led
);

    reg sel;

    always @(posedge clk) begin
        if (!rst_n) begin
            sel <= 1'b0;
        end else if (led_1[2] && !led_0[2]) begin
            sel <= 1'b1;
        end else if (led_0[2] && !led_1[2]) begin
            sel <= 1'b0;
        end
    end

    assign led = sel ? led_1 : led_0;

endmodule
