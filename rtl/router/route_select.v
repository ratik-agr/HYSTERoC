// =============================================================================
// route_select.v : choose ONE output port for a header flit (spec 5.5)
//
// Purely combinational. Inputs come from route_compute (xy_port, oe_cand), the
// registered neighbour-occupancy sideband (occ_*, avail_*) and the shared
// global active_mode. Output sel_port is a 5-bit one-hot mask (bit i = port id
// i: N0 S1 E2 W3 L4) or all-zero when nothing can be selected.
//
//   active_mode = XY    : sel = xy_port           (occupancy and oe_cand ignored)
//   active_mode = ADAPT : sel = the available Odd-Even candidate whose
//                         neighbour input FIFO has the LOWEST occupancy;
//                         ties are broken in the frozen order East, South,
//                         West, North (spec 5.5; separate from round-robin
//                         arbitration).
//
// Rules (all tested exhaustively in tb_route_select):
//   * A cardinal direction whose avail_* bit is 0 (mesh boundary) is never
//     selected, in either mode. Local is always available.
//   * Local has priority in adaptive mode. route_compute never combines Local
//     with another candidate (Local only at the destination), so this rule only
//     matters for illegal inputs.
//   * A single available candidate is selected whatever its occupancy.
//   * occ_* are registered, one-cycle-old values 0..4 (spec 9.4). Values 5..7
//     are not produced by input_fifo; their behaviour is not specified.
//   * sel_valid = |sel_port. With a real route_compute result it is 0 only when
//     the router has no packet to route (the caller then does not use sel_port);
//     an in-range candidate is never unavailable, which tb_route_select checks
//     for every router position and destination.
//
// The selection may change from cycle to cycle while a header is stalled
// because it follows the sideband. That is safe: nothing is reserved until the
// header transfer is accepted (spec 5.6), and every candidate is legal.
// Verilog-2001, no latches.
// =============================================================================
`include "hysteroc.vh"

module route_select #(
    parameter ADAPT_MARGIN = 2    // v6 default: 2. 0 = off. m>0: in adaptive mode keep the deterministic port unless another candidate's neighbour FIFO holds at least m flits fewer
) (
    input  wire        active_mode,        // 0 = XY, 1 = adaptive Odd-Even
    input  wire [4:0]  xy_port,            // from route_compute
    input  wire [4:0]  oe_cand,            // from route_compute

    input  wire [2:0]  occ_n,              // neighbour input-FIFO occupancy 0..4
    input  wire [2:0]  occ_s,
    input  wire [2:0]  occ_e,
    input  wire [2:0]  occ_w,
    input  wire        avail_n,            // 0 on a mesh boundary
    input  wire        avail_s,
    input  wire        avail_e,
    input  wire        avail_w,

    output wire [4:0]  sel_port,           // one-hot, or 0 if none
    output wire        sel_valid
);

    // availability per port id: bit0 N, bit1 S, bit2 E, bit3 W, bit4 Local
    wire [4:0] avail_mask = {1'b1, avail_w, avail_e, avail_s, avail_n};

    wire [4:0] xy_sel = xy_port & avail_mask;
    wire [4:0] oe_el  = oe_cand & avail_mask;

    wire n_el = oe_el[`HY_PORT_N];
    wire s_el = oe_el[`HY_PORT_S];
    wire e_el = oe_el[`HY_PORT_E];
    wire w_el = oe_el[`HY_PORT_W];
    wire l_el = oe_el[`HY_PORT_L];

    // Pre-compute pairwise occupancy comparisons from registered occ_q so
    // adaptive selection does not wait on a 4-stage serial comparator chain
    // after header decoding.
    wire lt_se = (occ_s < occ_e);
    wire lt_we = (occ_w < occ_e);
    wire lt_ne = (occ_n < occ_e);
    wire lt_ws = (occ_w < occ_s);
    wire lt_ns = (occ_n < occ_s);
    wire lt_nw = (occ_n < occ_w);

    // Pairwise tie-broken winner in order E, S, W, N
    wire a_e_win = e_el & (~s_el | ~lt_se) & (~w_el | ~lt_we) & (~n_el | ~lt_ne);
    wire a_s_win = s_el & (~e_el |  lt_se) & (~w_el | ~lt_ws) & (~n_el | ~lt_ns);
    wire a_w_win = w_el & (~e_el |  lt_we) & (~s_el |  lt_ws) & (~n_el | ~lt_nw);
    wire a_n_win = n_el & (~e_el |  lt_ne) & (~s_el |  lt_ns) & (~w_el |  lt_nw);

    wire [4:0] adapt_sel = {1'b0, a_w_win, a_e_win, a_s_win, a_n_win};

    // v6 relative bias towards the deterministic port (xy_port input = det port, an Odd-Even candidate
    // when DET_OE >= 1). Deviate only to a candidate that is at least ADAPT_MARGIN flits emptier.
    wire [4:0] det_el   = xy_sel & oe_el;
    wire       det_card = |det_el[3:0];

    // Margin comparisons depend only on registered occ_q
    wire m_es = ({1'b0, occ_e} + ADAPT_MARGIN <= {1'b0, occ_s});
    wire m_ew = ({1'b0, occ_e} + ADAPT_MARGIN <= {1'b0, occ_w});
    wire m_en = ({1'b0, occ_e} + ADAPT_MARGIN <= {1'b0, occ_n});

    wire m_se = ({1'b0, occ_s} + ADAPT_MARGIN <= {1'b0, occ_e});
    wire m_sw = ({1'b0, occ_s} + ADAPT_MARGIN <= {1'b0, occ_w});
    wire m_sn = ({1'b0, occ_s} + ADAPT_MARGIN <= {1'b0, occ_n});

    wire m_we = ({1'b0, occ_w} + ADAPT_MARGIN <= {1'b0, occ_e});
    wire m_ws = ({1'b0, occ_w} + ADAPT_MARGIN <= {1'b0, occ_s});
    wire m_wn = ({1'b0, occ_w} + ADAPT_MARGIN <= {1'b0, occ_n});

    wire m_ne = ({1'b0, occ_n} + ADAPT_MARGIN <= {1'b0, occ_e});
    wire m_ns = ({1'b0, occ_n} + ADAPT_MARGIN <= {1'b0, occ_s});
    wire m_nw = ({1'b0, occ_n} + ADAPT_MARGIN <= {1'b0, occ_w});

    wire q_e = e_el & ((det_el[`HY_PORT_S] & m_es) | (det_el[`HY_PORT_W] & m_ew) | (det_el[`HY_PORT_N] & m_en));
    wire q_s = s_el & ((det_el[`HY_PORT_E] & m_se) | (det_el[`HY_PORT_W] & m_sw) | (det_el[`HY_PORT_N] & m_sn));
    wire q_w = w_el & ((det_el[`HY_PORT_E] & m_we) | (det_el[`HY_PORT_S] & m_ws) | (det_el[`HY_PORT_N] & m_wn));
    wire q_n = n_el & ((det_el[`HY_PORT_E] & m_ne) | (det_el[`HY_PORT_S] & m_ns) | (det_el[`HY_PORT_W] & m_nw));

    wire d_e_win = q_e & (~q_s | ~lt_se) & (~q_w | ~lt_we) & (~q_n | ~lt_ne);
    wire d_s_win = q_s & (~q_e |  lt_se) & (~q_w | ~lt_ws) & (~q_n | ~lt_ns);
    wire d_w_win = q_w & (~q_e |  lt_we) & (~q_s |  lt_ws) & (~q_n | ~lt_nw);
    wire d_n_win = q_n & (~q_e |  lt_ne) & (~q_s |  lt_ns) & (~q_w |  lt_nw);

    wire       dev_found  = q_e | q_s | q_w | q_n;
    wire [4:0] dev_sel    = {1'b0, d_w_win, d_e_win, d_s_win, d_n_win};
    wire [4:0] margin_sel = dev_found ? dev_sel : det_el;
    wire       use_margin = (ADAPT_MARGIN != 0) && det_card;

    wire [4:0] adapt_final = l_el ? `HY_PM_L : (use_margin ? margin_sel : adapt_sel);

    assign sel_port  = (active_mode == `HY_MODE_XY) ? xy_sel : adapt_final;
    assign sel_valid = |sel_port;

endmodule
