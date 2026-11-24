// =============================================================================
// hysteroc_axi_lite.v : AXI4-Lite slave wrapper around hysteroc_pl_harness
//
// Register map (word offsets):
//   0x00 (RW) CTRL         : [0] enable, [1] soft_rst_n (def 1), [5:2] rate (def 4), [6] hotspot
//   0x04 (RO) STATUS       : [7:0] global_congestion, [15:8] global_raw, [18:16] ctrl_state,
//                            [19] active_mode, [20] req_mode, [21] transition_busy,
//                            [22] network_drained, [23] drain_timeout, [24] proto_err_any, [25] alloc_err_any
//   0x08 (RO) CYCLE_CNT    : 32-bit cycle counter
//   0x0C (RO) TRANSITIONS  : 32-bit mode transition counter
//   0x10 (RO) TOT_BLOCKED  : 32-bit total blocked cycles
//   0x14 (RO) TOT_DRAIN    : 32-bit total drain cycles
//   0x18 (RO) PKT_RX_CNT   : 32-bit ejected packet count
//   0x1C (RO) ROUTER_EMPTY : [15:0] router_empty
// Verilog-2001.
// =============================================================================
module hysteroc_axi_lite (
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,

    // AXI3 / AXI4-Lite Write Address
    input  wire [11:0] s_axi_awid,
    input  wire [5:0]  s_axi_awaddr,
    input  wire        s_axi_awvalid,
    output reg         s_axi_awready,

    // AXI3 / AXI4-Lite Write Data
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output reg         s_axi_wready,

    // AXI3 / AXI4-Lite Write Response
    output reg  [11:0] s_axi_bid,
    output reg  [1:0]  s_axi_bresp,
    output reg         s_axi_bvalid,
    input  wire        s_axi_bready,

    // AXI3 / AXI4-Lite Read Address
    input  wire [11:0] s_axi_arid,
    input  wire [5:0]  s_axi_araddr,
    input  wire        s_axi_arvalid,
    output reg         s_axi_arready,

    // AXI3 / AXI4-Lite Read Data
    output reg  [11:0] s_axi_rid,
    output reg  [31:0] s_axi_rdata,
    output reg  [1:0]  s_axi_rresp,
    output wire        s_axi_rlast,
    output reg         s_axi_rvalid,
    input  wire        s_axi_rready,

    // Board LEDs
    output wire [3:0]  led
);

    assign s_axi_rlast = 1'b1;

    reg [31:0] ctrl_reg;
    reg [5:0]  awaddr_latched;
    reg        aw_en;

    wire [31:0] status_word;
    wire [31:0] cycle_cnt;
    wire [31:0] transitions;
    wire [31:0] tot_blocked;
    wire [31:0] tot_drain;
    wire [31:0] pkt_rx_cnt;
    wire [15:0] router_empty;

    // AXI4-Lite write handshake
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_awready  <= 1'b0;
            s_axi_wready   <= 1'b0;
            s_axi_bvalid   <= 1'b0;
            s_axi_bresp    <= 2'b00;
            s_axi_bid      <= 12'd0;
            awaddr_latched <= 6'd0;
            aw_en          <= 1'b1;
            ctrl_reg       <= 32'h0000_0012; // soft_rst_n=1, rate=4, enable=0
        end else begin
            if (~s_axi_awready && s_axi_awvalid && s_axi_wvalid && aw_en) begin
                s_axi_awready  <= 1'b1;
                s_axi_wready   <= 1'b1;
                s_axi_bid      <= s_axi_awid;
                awaddr_latched <= s_axi_awaddr;
                aw_en          <= 1'b0;
            end else begin
                s_axi_awready <= 1'b0;
                s_axi_wready  <= 1'b0;
                if (s_axi_bvalid && s_axi_bready)
                    aw_en <= 1'b1;
            end

            if (s_axi_awready && s_axi_awvalid && s_axi_wready && s_axi_wvalid) begin
                if (awaddr_latched[4:2] == 3'd0) begin
                    if (s_axi_wstrb[0]) ctrl_reg[7:0]   <= s_axi_wdata[7:0];
                    if (s_axi_wstrb[1]) ctrl_reg[15:8]  <= s_axi_wdata[15:8];
                    if (s_axi_wstrb[2]) ctrl_reg[23:16] <= s_axi_wdata[23:16];
                    if (s_axi_wstrb[3]) ctrl_reg[31:24] <= s_axi_wdata[31:24];
                end
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00;
            end else if (s_axi_bvalid && s_axi_bready) begin
                s_axi_bvalid <= 1'b0;
            end
        end
    end

    // AXI4-Lite read handshake
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rresp   <= 2'b00;
            s_axi_rid     <= 12'd0;
            s_axi_rdata   <= 32'd0;
        end else begin
            if (~s_axi_arready && s_axi_arvalid && ~s_axi_rvalid) begin
                s_axi_arready <= 1'b1;
                s_axi_rvalid  <= 1'b1;
                s_axi_rresp   <= 2'b00;
                s_axi_rid     <= s_axi_arid;
                case (s_axi_araddr[4:2])
                    3'd0: s_axi_rdata <= ctrl_reg;
                    3'd1: s_axi_rdata <= status_word;
                    3'd2: s_axi_rdata <= cycle_cnt;
                    3'd3: s_axi_rdata <= transitions;
                    3'd4: s_axi_rdata <= tot_blocked;
                    3'd5: s_axi_rdata <= tot_drain;
                    3'd6: s_axi_rdata <= pkt_rx_cnt;
                    3'd7: s_axi_rdata <= {16'd0, router_empty};
                endcase
            end else begin
                s_axi_arready <= 1'b0;
                if (s_axi_rvalid && s_axi_rready)
                    s_axi_rvalid <= 1'b0;
            end
        end
    end

    hysteroc_pl_harness u_harness (
        .clk             (s_axi_aclk),
        .rst_n           (s_axi_aresetn),
        .ctrl_enable     (ctrl_reg[0]),
        .ctrl_soft_rst_n (ctrl_reg[1]),
        .ctrl_rate       (ctrl_reg[5:2]),
        .ctrl_hotspot    (ctrl_reg[6]),
        .status_word     (status_word),
        .cycle_cnt       (cycle_cnt),
        .transitions     (transitions),
        .tot_blocked     (tot_blocked),
        .tot_drain       (tot_drain),
        .pkt_rx_cnt      (pkt_rx_cnt),
        .router_empty    (router_empty),
        .led             (led)
    );

endmodule
