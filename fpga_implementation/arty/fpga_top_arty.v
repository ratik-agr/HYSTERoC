// =============================================================================
// fpga_top_arty.v : Top-level wrapper for Digilent Arty A7-100T / A7-35T
//
// Uses Artix-7 PLLE2_BASE to convert 100 MHz board oscillator (CLK100MHZ) to
// 80 MHz system clock (VCO = 800 MHz / 10 = 80.0 MHz).
// =============================================================================
`include "hysteroc.vh"

module fpga_top_arty #(
    parameter       XY_ONLY                  = 0,
    parameter       DUAL                     = 1,
    parameter       USE_EWMA                 = 1,
    parameter [7:0] THIGH                    = `HY_THIGH_DEFAULT,
    parameter [7:0] TLOW                     = `HY_TLOW_DEFAULT,
    parameter [7:0] THRESH_SINGLE            = `HY_BASE_THRESH,
    parameter       SAMPLE_PERIOD            = `HY_SAMPLE_PERIOD_DEFAULT,
    parameter       WATCHDOG_LIMIT_CYCLES    = `HY_WATCHDOG_LIMIT_DEFAULT,
    parameter       POST_RESUME_MASK_CYCLES  = `HY_POST_RESUME_MASK_DEFAULT,
    parameter       ENABLE_STATS             = 0,
    parameter       DRAIN_CONFIRM            = 2,
    parameter       ADAPT_MARGIN             = 2,
    parameter       DET_VARIANT              = 2,
    parameter       SWITCH_POLICY            = 1
) (
    input  wire       CLK100MHZ,
    input  wire       ck_rst,        // active-low reset button
    input  wire [3:0] sw,            // [1:0]=pattern, [3:2]=load
    input  wire [0:0] btn,           // btn[0] = trigger new measurement run
    output wire       uart_rxd_out,  // FPGA TX -> FTDI USB-UART
    output wire [3:0] led
);

    // ------------------------------------------------------------------
    // 100 MHz -> 80 MHz PLL
    // ------------------------------------------------------------------
    wire clk_ibuf;
    wire clk_fb, clk_fb_buf;
    wire clk_80_raw, clk_80;
    wire pll_locked;

    IBUF u_ibuf_clk (
        .I (CLK100MHZ),
        .O (clk_ibuf)
    );

    PLLE2_BASE #(
        .BANDWIDTH          ("OPTIMIZED"),
        .CLKFBOUT_MULT      (8),          // 100 MHz * 8 = 800 MHz VCO
        .CLKFBOUT_PHASE     (0.0),
        .CLKIN1_PERIOD      (10.000),
        .CLKOUT0_DIVIDE     (10),         // 800 MHz / 10 = 80.0 MHz
        .CLKOUT0_DUTY_CYCLE (0.5),
        .CLKOUT0_PHASE      (0.0),
        .DIVCLK_DIVIDE      (1),
        .STARTUP_WAIT       ("FALSE")
    ) u_pll (
        .CLKOUT0  (clk_80_raw),
        .CLKOUT1  (),
        .CLKOUT2  (),
        .CLKOUT3  (),
        .CLKOUT4  (),
        .CLKOUT5  (),
        .CLKFBOUT (clk_fb),
        .LOCKED   (pll_locked),
        .CLKIN1   (clk_ibuf),
        .PWRDWN   (1'b0),
        .RST      (1'b0),
        .CLKFBIN  (clk_fb_buf)
    );

    BUFG u_bufg_fb (
        .I (clk_fb),
        .O (clk_fb_buf)
    );

    BUFG u_bufg_clk80 (
        .I (clk_80_raw),
        .O (clk_80)
    );

    // ------------------------------------------------------------------
    // 2-FF synchronous active-low reset synchronizer (external ck_rst + PLL lock)
    // ------------------------------------------------------------------
    reg rst_sync1, rst_sync2;
    wire raw_rst_n = ck_rst & pll_locked;
    always @(posedge clk_80) begin
        if (!raw_rst_n) begin
            rst_sync1 <= 1'b0;
            rst_sync2 <= 1'b0;
        end else begin
            rst_sync1 <= 1'b1;
            rst_sync2 <= rst_sync1;
        end
    end

    hysteroc_bist_uart #(
        .CLK_HZ                  (80000000),
        .BAUD_HZ                 (115200),
        .WARMUP_CYCLES           (32'd2000),
        .MEASURE_CYCLES          (32'd40000),
        .DEBOUNCE_CYCLES         (1600000),
        .XY_ONLY                 (XY_ONLY),
        .DUAL                    (DUAL),
        .USE_EWMA                (USE_EWMA),
        .THIGH                   (THIGH),
        .TLOW                    (TLOW),
        .THRESH_SINGLE           (THRESH_SINGLE),
        .SAMPLE_PERIOD           (SAMPLE_PERIOD),
        .WATCHDOG_LIMIT_CYCLES   (WATCHDOG_LIMIT_CYCLES),
        .POST_RESUME_MASK_CYCLES (POST_RESUME_MASK_CYCLES),
        .ENABLE_STATS            (ENABLE_STATS),
        .DRAIN_CONFIRM           (DRAIN_CONFIRM),
        .ADAPT_MARGIN            (ADAPT_MARGIN),
        .DET_VARIANT             (DET_VARIANT),
        .SWITCH_POLICY           (SWITCH_POLICY)
    ) u_bist (
        .clk         (clk_80),
        .rst_n       (rst_sync2),
        .sw          (sw),
        .btn_run     (btn[0]),
        .uart_tx_out (uart_rxd_out),
        .led         (led)
    );

endmodule
