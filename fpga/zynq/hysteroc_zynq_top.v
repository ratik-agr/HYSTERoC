// =============================================================================
// hysteroc_zynq_top.v : Top-level Zynq-7000 SoC wrapper
//
// Instantiates the Zynq-7000 PS7 hard macro directly (FCLKCLK[0] + MAXIGP0)
// connected to hysteroc_axi_lite (wrapping noc_top + PL traffic harness).
// Verilog-2001.
// =============================================================================
module hysteroc_zynq_top (
    inout  wire [14:0] DDR_addr,
    inout  wire [2:0]  DDR_ba,
    inout  wire        DDR_cas_n,
    inout  wire        DDR_ck_n,
    inout  wire        DDR_ck_p,
    inout  wire        DDR_cke,
    inout  wire        DDR_cs_n,
    inout  wire [3:0]  DDR_dm,
    inout  wire [31:0] DDR_dq,
    inout  wire [3:0]  DDR_dqs_n,
    inout  wire [3:0]  DDR_dqs_p,
    inout  wire        DDR_odt,
    inout  wire        DDR_ras_n,
    inout  wire        DDR_reset_n,
    inout  wire        DDR_vrn,
    inout  wire        DDR_vrp,
    inout  wire        DDR_we_n,
    inout  wire [53:0] MIO,
    inout  wire        PS_CLK,
    inout  wire        PS_PORB,
    inout  wire        PS_SRSTB,
    output wire [3:0]  led
);

    wire [3:0]  fclk_clk;
    wire [3:0]  fclk_resetn;
    wire        fclk0;

    BUFG u_fclk_buf (
        .I (fclk_clk[0]),
        .O (fclk0)
    );

    // Synchronize FCLKRESETN[0] to fclk0
    reg [1:0] rst_sync;
    always @(posedge fclk0 or negedge fclk_resetn[0]) begin
        if (!fclk_resetn[0])
            rst_sync <= 2'b00;
        else
            rst_sync <= {rst_sync[0], 1'b1};
    end
    wire aresetn = rst_sync[1];

    wire [11:0] gp0_awid, gp0_bid, gp0_arid, gp0_rid;
    wire [31:0] gp0_awaddr, gp0_araddr, gp0_wdata, gp0_rdata;
    wire [3:0]  gp0_wstrb;
    wire [1:0]  gp0_bresp, gp0_rresp;
    wire        gp0_awvalid, gp0_awready;
    wire        gp0_wvalid,  gp0_wready;
    wire        gp0_bvalid,  gp0_bready;
    wire        gp0_arvalid, gp0_arready;
    wire        gp0_rvalid,  gp0_rready, gp0_rlast;

    PS7 u_ps7 (
        .DDRA          (DDR_addr),
        .DDRBA         (DDR_ba),
        .DDRCASB       (DDR_cas_n),
        .DDRCKE        (DDR_cke),
        .DDRCKN        (DDR_ck_n),
        .DDRCKP        (DDR_ck_p),
        .DDRCSB        (DDR_cs_n),
        .DDRDM         (DDR_dm),
        .DDRDQ         (DDR_dq),
        .DDRDQSN       (DDR_dqs_n),
        .DDRDQSP       (DDR_dqs_p),
        .DDRDRSTB      (DDR_reset_n),
        .DDRODT        (DDR_odt),
        .DDRRASB       (DDR_ras_n),
        .DDRVRN        (DDR_vrn),
        .DDRVRP        (DDR_vrp),
        .DDRWEB        (DDR_we_n),
        .MIO           (MIO),
        .PSCLK         (PS_CLK),
        .PSPORB        (PS_PORB),
        .PSSRSTB       (PS_SRSTB),

        .FCLKCLK       (fclk_clk),
        .FCLKRESETN    (fclk_resetn),
        .FCLKCLKTRIGN  (4'b0000),

        .MAXIGP0ACLK   (fclk0),
        .MAXIGP0AWID   (gp0_awid),
        .MAXIGP0AWADDR (gp0_awaddr),
        .MAXIGP0AWVALID(gp0_awvalid),
        .MAXIGP0AWREADY(gp0_awready),
        .MAXIGP0WDATA  (gp0_wdata),
        .MAXIGP0WSTRB  (gp0_wstrb),
        .MAXIGP0WVALID (gp0_wvalid),
        .MAXIGP0WREADY (gp0_wready),
        .MAXIGP0BID    (gp0_bid),
        .MAXIGP0BRESP  (gp0_bresp),
        .MAXIGP0BVALID (gp0_bvalid),
        .MAXIGP0BREADY (gp0_bready),
        .MAXIGP0ARID   (gp0_arid),
        .MAXIGP0ARADDR (gp0_araddr),
        .MAXIGP0ARVALID(gp0_arvalid),
        .MAXIGP0ARREADY(gp0_arready),
        .MAXIGP0RID    (gp0_rid),
        .MAXIGP0RDATA  (gp0_rdata),
        .MAXIGP0RRESP  (gp0_rresp),
        .MAXIGP0RLAST  (gp0_rlast),
        .MAXIGP0RVALID (gp0_rvalid),
        .MAXIGP0RREADY (gp0_rready)
    );

    hysteroc_axi_lite u_hysteroc_axi (
        .s_axi_aclk    (fclk0),
        .s_axi_aresetn (aresetn),
        .s_axi_awid    (gp0_awid),
        .s_axi_awaddr  (gp0_awaddr[5:0]),
        .s_axi_awvalid (gp0_awvalid),
        .s_axi_awready (gp0_awready),
        .s_axi_wdata   (gp0_wdata),
        .s_axi_wstrb   (gp0_wstrb),
        .s_axi_wvalid  (gp0_wvalid),
        .s_axi_wready  (gp0_wready),
        .s_axi_bid     (gp0_bid),
        .s_axi_bresp   (gp0_bresp),
        .s_axi_bvalid  (gp0_bvalid),
        .s_axi_bready  (gp0_bready),
        .s_axi_arid    (gp0_arid),
        .s_axi_araddr  (gp0_araddr[5:0]),
        .s_axi_arvalid (gp0_arvalid),
        .s_axi_arready (gp0_arready),
        .s_axi_rid     (gp0_rid),
        .s_axi_rdata   (gp0_rdata),
        .s_axi_rresp   (gp0_rresp),
        .s_axi_rlast   (gp0_rlast),
        .s_axi_rvalid  (gp0_rvalid),
        .s_axi_rready  (gp0_rready),
        .led           (led)
    );

endmodule
