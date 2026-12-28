// =============================================================================
// hysteroc_axi_lite_tb.v : Self-checking testbench for hysteroc_axi_lite
// =============================================================================
`timescale 1ns/1ps

module hysteroc_axi_lite_tb;

    reg         s_axi_aclk = 1'b0;
    reg         s_axi_aresetn = 1'b0;
    reg  [7:0]  s_axi_awaddr = 8'd0;
    reg  [2:0]  s_axi_awprot = 3'd0;
    reg         s_axi_awvalid = 1'b0;
    wire        s_axi_awready;
    reg  [31:0] s_axi_wdata = 32'd0;
    reg  [3:0]  s_axi_wstrb = 4'hF;
    reg         s_axi_wvalid = 1'b0;
    wire        s_axi_wready;
    wire [1:0]  s_axi_bresp;
    wire        s_axi_bvalid;
    reg         s_axi_bready = 1'b0;
    reg  [7:0]  s_axi_araddr = 8'd0;
    reg  [2:0]  s_axi_arprot = 3'd0;
    reg         s_axi_arvalid = 1'b0;
    wire        s_axi_arready;
    wire [31:0] s_axi_rdata;
    wire [1:0]  s_axi_rresp;
    wire        s_axi_rvalid;
    reg         s_axi_rready = 1'b0;
    reg [3:0]   btn = 4'b0000;
    wire [3:0]  led;

    always #5 s_axi_aclk = ~s_axi_aclk; // 100 MHz

    hysteroc_axi_lite #(
        .ENABLE_STATS (0),
        .SWITCH_POLICY(1),
        .DET_VARIANT  (2),
        .ADAPT_MARGIN (2),
        .DEBOUNCE_BITS(2)
    ) dut (
        .s_axi_aclk    (s_axi_aclk),
        .s_axi_aresetn (s_axi_aresetn),
        .s_axi_awaddr  (s_axi_awaddr),
        .s_axi_awprot  (s_axi_awprot),
        .s_axi_awvalid (s_axi_awvalid),
        .s_axi_awready (s_axi_awready),
        .s_axi_wdata   (s_axi_wdata),
        .s_axi_wstrb   (s_axi_wstrb),
        .s_axi_wvalid  (s_axi_wvalid),
        .s_axi_wready  (s_axi_wready),
        .s_axi_bresp   (s_axi_bresp),
        .s_axi_bvalid  (s_axi_bvalid),
        .s_axi_bready  (s_axi_bready),
        .s_axi_araddr  (s_axi_araddr),
        .s_axi_arprot  (s_axi_arprot),
        .s_axi_arvalid (s_axi_arvalid),
        .s_axi_arready (s_axi_arready),
        .s_axi_rdata   (s_axi_rdata),
        .s_axi_rresp   (s_axi_rresp),
        .s_axi_rvalid  (s_axi_rvalid),
        .s_axi_rready  (s_axi_rready),
        .btn           (btn),
        .led           (led)
    );

    task axi_write;
        input [7:0]  addr;
        input [31:0] data;
        begin
            @(negedge s_axi_aclk);
            s_axi_awaddr  = addr;
            s_axi_awvalid = 1'b1;
            s_axi_wdata   = data;
            s_axi_wstrb   = 4'hF;
            s_axi_wvalid  = 1'b1;
            s_axi_bready  = 1'b1;
            @(posedge s_axi_aclk);
            while (!(s_axi_awready && s_axi_wready)) @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_awvalid = 1'b0;
            s_axi_wvalid  = 1'b0;
            while (!s_axi_bvalid) @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_bready  = 1'b0;
        end
    endtask

    task axi_read;
        input  [7:0]  addr;
        output [31:0] data;
        begin
            @(negedge s_axi_aclk);
            s_axi_araddr  = addr;
            s_axi_arvalid = 1'b1;
            s_axi_rready  = 1'b1;
            @(posedge s_axi_aclk);
            while (!s_axi_arready) @(posedge s_axi_aclk);
            @(negedge s_axi_aclk);
            s_axi_arvalid = 1'b0;
            while (!s_axi_rvalid) @(posedge s_axi_aclk);
            data = s_axi_rdata;
            @(negedge s_axi_aclk);
            s_axi_rready  = 1'b0;
        end
    endtask

    reg [31:0] magic, status, w_pkts, w_switches, w_ej_flits, w_lat_tot, w_lat_net, dropped, btn_st;
    integer polls;

    initial begin
        s_axi_aresetn = 1'b0;
        repeat (5) @(posedge s_axi_aclk);
        s_axi_aresetn = 1'b1;
        repeat (2) @(posedge s_axi_aclk);

        axi_read(8'h18, magic);
        if (magic !== 32'h4859_5336) begin
            $display("FAIL: unexpected MAGIC_VER = 0x%08x", magic);
            $fatal(1);
        end

        // Configure warmup=100, measure=500, rate=6554 (~0.40 flits/node/cyc), pattern=2 (Transpose)
        axi_write(8'h10, 32'd100);
        axi_write(8'h14, 32'd500);
        axi_write(8'h04, {8'd64, 4'd0, 1'b0, 3'd2, 16'd6554});
        // Pulse soft_reset then start run_enable=1
        axi_write(8'h00, 32'h0000_0002);
        axi_write(8'h00, 32'h0000_0001);

        polls = 0;
        status = 32'd0;
        while ((status[0] == 1'b0) && (polls < 200)) begin
            repeat (10) @(posedge s_axi_aclk);
            axi_read(8'h20, status);
            polls = polls + 1;
        end

        if (status[0] !== 1'b1) begin
            $display("FAIL: meas_done never asserted (status=0x%08x)", status);
            $fatal(1);
        end

        axi_read(8'h84, w_pkts);
        axi_read(8'h30, w_switches);
        axi_read(8'hA0, w_ej_flits);
        axi_read(8'h88, w_lat_tot);
        axi_read(8'h90, w_lat_net);
        axi_read(8'hB0, dropped);

        $display("STATUS=0x%08x w_pkts=%0d w_ej_flits=%0d w_switches=%0d lat_tot_sum=%0d lat_net_sum=%0d dropped=%0d led=0x%0x",
                 status, w_pkts, w_ej_flits, w_switches, w_lat_tot, w_lat_net, dropped, led);

        if (w_pkts == 0 || (status[10:5] != 6'd0)) begin
            $display("FAIL: w_pkts=%0d or error bits set (status[10:5]=%b)", w_pkts, status[10:5]);
            $fatal(1);
        end

        // Test debounced pushbuttons and W1C sticky latch at 0xB8
        btn = 4'b0001;
        repeat (10) @(posedge s_axi_aclk);
        btn = 4'b0000;
        repeat (10) @(posedge s_axi_aclk);
        axi_read(8'hB8, btn_st);
        if (btn_st[11:8] !== 4'b0001 || btn_st[3:0] !== 4'b0000) begin
            $display("FAIL: BTN0 latch mismatch (btn_st=0x%08x)", btn_st);
            $fatal(1);
        end
        axi_write(8'hB8, 32'h0000_0100); // W1C BTN0
        axi_read(8'hB8, btn_st);
        if (btn_st[11:8] !== 4'b0000) begin
            $display("FAIL: BTN0 W1C did not clear (btn_st=0x%08x)", btn_st);
            $fatal(1);
        end

        btn = 4'b0010;
        repeat (10) @(posedge s_axi_aclk);
        axi_read(8'hB8, btn_st);
        if (btn_st[11:8] !== 4'b0010 || btn_st[3:0] !== 4'b0010) begin
            $display("FAIL: BTN1 level/latch mismatch (btn_st=0x%08x)", btn_st);
            $fatal(1);
        end
        btn = 4'b0000;
        repeat (10) @(posedge s_axi_aclk);
        axi_write(8'hB8, 32'h0000_0200); // W1C BTN1
        axi_read(8'hB8, btn_st);
        if (btn_st[11:8] !== 4'b0000 || btn_st[3:0] !== 4'b0000) begin
            $display("FAIL: BTN1 W1C did not clear (btn_st=0x%08x)", btn_st);
            $fatal(1);
        end

        $display("*** HYSTERoC AXI4-Lite TB PASSED ***");
        $finish;
    end

endmodule
