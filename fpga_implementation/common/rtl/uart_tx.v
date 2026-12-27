// =============================================================================
// uart_tx.v : 8N1 UART transmitter (Verilog-2001)
// =============================================================================
module uart_tx #(
    parameter CLK_HZ  = 80000000,
    parameter BAUD_HZ = 115200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output reg        tx_busy,
    output reg        tx_out
);

    localparam integer DIV = (CLK_HZ / BAUD_HZ);

    reg [15:0] clk_cnt;
    reg [3:0]  bit_idx;
    reg [9:0]  shift_reg;

    always @(posedge clk) begin
        if (!rst_n) begin
            tx_busy   <= 1'b0;
            tx_out    <= 1'b1;
            clk_cnt   <= 16'd0;
            bit_idx   <= 4'd0;
            shift_reg <= 10'h3FF;
        end else if (!tx_busy) begin
            tx_out <= 1'b1;
            if (tx_start) begin
                shift_reg <= {1'b1, tx_data, 1'b0}; // stop, 8 data LSB-first, start
                tx_busy   <= 1'b1;
                clk_cnt   <= 16'd0;
                bit_idx   <= 4'd0;
            end
        end else begin
            tx_out <= shift_reg[0];
            if (clk_cnt == DIV - 1) begin
                clk_cnt <= 16'd0;
                if (bit_idx == 4'd9) begin
                    tx_busy <= 1'b0;
                    tx_out  <= 1'b1;
                end else begin
                    shift_reg <= {1'b1, shift_reg[9:1]};
                    bit_idx   <= bit_idx + 4'd1;
                end
            end else begin
                clk_cnt <= clk_cnt + 16'd1;
            end
        end
    end

endmodule
