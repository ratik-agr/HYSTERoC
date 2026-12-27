# Graph Report - HYSTERoC  (2026-12-27)

## Corpus Check
- 105 files · ~87,507 words
- Verdict: corpus is large enough that graph structure adds value.
- Unclassified: 35 file(s) not represented in the graph (top: .rpt 14, .csv 4, .xdc 4)

## Summary
- 597 nodes · 737 edges · 57 communities (28 shown, 29 thin omitted)
- Extraction: 95% EXTRACTED · 5% INFERRED · 0% AMBIGUOUS · INFERRED: 39 edges (avg confidence: 0.9)
- Token cost: 0 input · 0 output

## Community Hubs (Navigation)
- FPGA Top Wrappers & Testbenches
- NoC Architecture & Control Docs
- Noxim Analysis & Plot Scripts
- UVM Test Suite (hy_tests_pkg)
- UVM Virtual Sequences
- GitHub Actions CI Workflow
- Frozen Design Decisions (D10-D17)
- FPGA UART Telemetry Readers
- UVM Functional Coverage
- UVM Scoreboard
- Noxim Benchmark Integration
- UVM Inject/Eject Monitors
- UVM Verification Agents
- UVM Hop Monitor
- UVM Protocol Checker
- Congestion & EWMA RTL
- Synopsis Report & Literature
- UVM Environment Assembly
- Hysteresis Core Concepts & README
- UVM Reference Model
- Release History & Changelog
- Scoreboard Core Logic
- UVM Packet Sequence Item
- UVM Inject Driver
- UVM Base Sequences
- AGENTS.md Engineering Rules
- UVM Sink Driver
- UVM Configuration Object
- Throughput & Latency Plots
- Switching Stability & Trace Plots
- Drain-and-Switch Policy (v1)
- No-Drain Direct Switch (v2)
- Traffic Generator RTL
- UVM Runner Script
- UVM Sequencer
- Packet Sink RTL
- Direct Mode Switch RTL
- Transition Controller RTL
- Input FIFO RTL
- Packet Tracker RTL
- Round-Robin Arbiter RTL
- Route Compute RTL
- Route Select RTL
- SVA Assertions
- UVM Package Shell
- Arty A7-100T Board Photo

## God Nodes (most connected - your core abstractions)
1. `DECISIONS.md Architecture Decision Log` - 32 edges
2. `hy_base_test` - 26 edges
3. `hy_coverage` - 20 edges
4. `hy_scoreboard` - 19 edges
5. `hy_vseq_base` - 15 edges
6. `hy_port_monitor_base` - 14 edges
7. `HYSTERoC (Overview & README)` - 13 edges
8. `HYSTERoC Mini-Project Synopsis Report` - 12 edges
9. `hy_inject_agent` - 10 edges
10. `hy_hop_monitor` - 10 edges

## Surprising Connections (you probably didn't know these)
- `Hysteresis Stability Under Load (Hardware)` --conceptually_related_to--> `HYSTEROC_V6 Noxim Mode`  [INFERRED]
  fpga_implementation/arty/results/README.md → benchmarks/noxim/README.md
- `Arty Hardware vs. Verilator & Analytical Bounds` --conceptually_related_to--> `Verilator RTL Harness (hy_wrap.v, sim_main.cpp)`  [INFERRED]
  fpga_implementation/arty/results/README.md → benchmarks/noxim/README.md
- `FPGA Integration Overview` --references--> `FPGA Implementation Suite (p1p_nodrain_v6 @ 80 MHz)`  [EXTRACTED]
  fpga/README.md → fpga_implementation/README.md
- `hy_wrap` --instantiates--> `performance_monitor`  [EXTRACTED]
  benchmarks/noxim/rtl_harness/hy_wrap.v → rtl/bench/performance_monitor.v
- `hy_wrap` --instantiates--> `noc_top`  [EXTRACTED]
  benchmarks/noxim/rtl_harness/hy_wrap.v → rtl/top/noc_top.v

## Import Cycles
- 1-file cycle: `tb/env/test.sv -> tb/env/test.sv`
- 1-file cycle: `tb/pkg/hy_pkg.sv -> tb/pkg/hy_pkg.sv`
- 1-file cycle: `tb/tests/hy_tests_pkg.sv -> tb/tests/hy_tests_pkg.sv`

## Hyperedges (group relationships)
- **HYSTERoC Hysteresis Control Loop** — readme_ewma_filter_concept, readme_dual_threshold_hysteresis, decisions_d11_congestion_signal, decisions_d12_ewma_alpha, decisions_d13_global_max, decisions_d14_thresholds, decisions_d15_req_mode_single_writer [EXTRACTED 1.00]
- **Routing Mode-Switch Policies & Variants** — readme_drain_and_switch, readme_no_drain_policy, decisions_d16_drain_switch, decisions_d17_transition_fsm, decisions_d18_nodrain_switch, decisions_d19_det_variants, decisions_d20_adapt_margin [EXTRACTED 1.00]
- **Literature Foundations of HYSTERoC** — synopsis_report_dally_towles, synopsis_report_dyad, synopsis_report_papaphilippou, synopsis_report_pcadahr, synopsis_report_thielmann_hans, synopsis_report_research_gap [EXTRACTED 1.00]
- **Wormhole Router Datapath Pipeline** — docs_architecture_input_fifo, docs_architecture_packet_tracker, docs_architecture_route_compute, docs_architecture_route_select, docs_architecture_switch_allocator, docs_architecture_crossbar [EXTRACTED 1.00]
- **Global Hysteresis Mode-Switching Control Loop** — docs_architecture_congestion_estimator, docs_architecture_ewma_filter, docs_architecture_hysteresis_controller, docs_architecture_drain_detector, docs_architecture_transition_controller, docs_architecture_mode_switch_direct [EXTRACTED 1.00]
- **HYSTERoC v6 Verification and Benchmarking Evidence** — docs_experiments_v6_results, docs_noxim_benchmark_same_sim, docs_noxim_benchmark_cross_sim, docs_verification_dwell_cdg_evidence [INFERRED 0.85]
- **Noxim & Verilator v6 Benchmark Suite** — benchmarks_noxim_readme_suite, benchmarks_noxim_readme_hysteroc_v6, benchmarks_noxim_readme_noxim_patch, benchmarks_noxim_readme_rtl_harness, benchmarks_noxim_readme_scripts, benchmarks_noxim_traffic_complement_table, benchmarks_noxim_traffic_transpose_nodiag_table [EXTRACTED 1.00]
- **80 MHz FPGA Board Targets (p1p_nodrain_v6)** — fpga_implementation_readme_hub, fpga_implementation_arty_readme_board, fpga_implementation_nexys_readme_board, fpga_implementation_z2_readme_board, fpga_implementation_readme_common_wrappers [EXTRACTED 1.00]
- **Hardware-to-Simulation Validation** — fpga_implementation_arty_results_readme_verification, fpga_implementation_arty_results_readme_sim_comparison, fpga_implementation_arty_results_readme_hysteresis_stability, benchmarks_noxim_readme_rtl_harness, fpga_implementation_common_ooc_reports_xc7z020clg400_1_summary_ooc [INFERRED 0.85]

## Communities (57 total, 29 thin omitted)

### Community 0 - "FPGA Top Wrappers & Testbenches"
Cohesion: 0.05
Nodes (20): hy_wrap, tb_trace_dump, fpga_top_arty, fpga_perf_monitor, hysteroc_bist_uart, uart_tx, hysteroc_axi_lite_tb, axi_read (+12 more)

### Community 1 - "NoC Architecture & Control Docs"
Cohesion: 0.06
Nodes (37): congestion_estimator, crossbar (5x5 Mux Matrix), Architecture Reference (architecture.md), drain_detector, ewma_filter (alpha=1/8 Fixed-Point), hysteresis_controller, input_fifo (Depth-4 FWFT FIFO), 4x4 Wormhole Mesh Network Model (+29 more)

### Community 2 - "Noxim Analysis & Plot Scripts"
Cohesion: 0.11
Nodes (12): save_and_copy(), compile_and_run(), main(), make_plot(), mode_stats(), write_csv(), save_and_copy(), main() (+4 more)

### Community 3 - "UVM Test Suite (hy_tests_pkg)"
Cohesion: 0.09
Nodes (37): hy_all_pairs_test, hy_backpressure_test, hy_base_test, build_phase, configure, end_of_elaboration_phase, get_param, plus (+29 more)

### Community 4 - "UVM Virtual Sequences"
Cohesion: 0.10
Nodes (32): disable, hy_load_ctl, hy_pattern_e, hy_vseq_all_pairs, hy_vseq_backpressure, hy_vseq_base, kill_traffic, hy_vseq_compare (+24 more)

### Community 5 - "GitHub Actions CI Workflow"
Cohesion: 0.11
Nodes (23): name, runs-on, steps, jobs, docs, lint, verilator, name (+15 more)

### Community 7 - "FPGA UART Telemetry Readers"
Cohesion: 0.16
Nodes (12): decode_line(), main(), decode_line(), main(), main(), parse_cfg_info(), read_u48(), run_point() (+4 more)

### Community 8 - "UVM Functional Coverage"
Cohesion: 0.12
Nodes (19): covergroup, hy_cfg, hy_coverage, build_phase, cong_name, hit, mode_name, reg_bins (+11 more)

### Community 9 - "UVM Scoreboard"
Cohesion: 0.13
Nodes (19): hy_cfg, hy_hop_ev, hy_item, hy_pkt_rec, hy_sb_core, hy_scoreboard, build_phase, check_phase (+11 more)

### Community 10 - "Noxim Benchmark Integration"
Cohesion: 0.15
Nodes (17): DYAD Routing (Instrumented), HYSTEROC_V6 Noxim Mode, noxim_v6.patch, Verilator RTL Harness (hy_wrap.v, sim_main.cpp), Benchmark Sweep & Analysis Scripts, Noxim & Verilator Benchmark Suite (v6), Complement Traffic Table (pat=3), Transpose Without Diagonal Traffic Table (pat=2) (+9 more)

### Community 11 - "UVM Inject/Eject Monitors"
Cohesion: 0.14
Nodes (17): hy_cfg, hy_eject_monitor, sample_edge, hy_flit_t, hy_inject_monitor, sample_edge, hy_item, hy_port_monitor_base (+9 more)

### Community 12 - "UVM Verification Agents"
Cohesion: 0.17
Nodes (16): hy_cfg, hy_eject_agent, build_phase, connect_phase, hy_eject_monitor, hy_inject_agent, build_phase, connect_phase (+8 more)

### Community 13 - "UVM Hop Monitor"
Cohesion: 0.15
Nodes (12): hy_cfg, hy_hop_ev, hy_hop_monitor, bad, build_phase, check_port, port_exists, report_phase (+4 more)

### Community 14 - "UVM Protocol Checker"
Cohesion: 0.16
Nodes (12): hy_cfg, hy_model, hy_obs_t, hy_protocol_checker, build_phase, check_phase, emit_errors, report_phase (+4 more)

### Community 15 - "Congestion & EWMA RTL"
Cohesion: 0.14
Nodes (5): congestion_estimator, ewma_filter, crossbar, noc_router, switch_allocator

### Community 16 - "Synopsis Report & Literature"
Cohesion: 0.17
Nodes (13): Release v6.2: Noxim & Verilator Benchmark Suite, Noxim v6 Benchmark Summary, Dally & Towles (2001) Route Packets, Not Wires, HYSTERoC Mini-Project Synopsis Report, Hu & Marculescu (2004) DyAD Hybrid Routing, Mehranzadeh et al. (2008) FADyAD, Manzoor et al. (2022) PAAD Hybrid Router, Papaphilippou & Van Chu (2024) 2D Mesh Deadlock Avoidance (+5 more)

### Community 17 - "UVM Environment Assembly"
Cohesion: 0.18
Nodes (11): hy_cfg, hy_coverage, hy_env, build_phase, connect_phase, hy_hop_monitor, hy_protocol_checker, hy_scoreboard (+3 more)

### Community 18 - "Hysteresis Core Concepts & README"
Cohesion: 0.22
Nodes (6): Dual-Threshold Hysteresis (THIGH=160, TLOW=96), EWMA Congestion Filter (alpha = 1/8), HYSTERoC (Overview & README), 18-bit Flit & 4-flit Packet Contract, Ping-Pong Mode Oscillation, UVM 1.2 Verification Summary

### Community 19 - "UVM Reference Model"
Cohesion: 0.18
Nodes (10): hy_model, blk_of, cong_of, err, map_occ, nbr_occ, popc, reset (+2 more)

### Community 20 - "Release History & Changelog"
Cohesion: 0.22
Nodes (8): CHANGELOG.md Version History, Release v3.0: Source-Parity Route (oe_par), Release v4.0: Unified UVM Environment, Release v5.0: Column Balancing Route (oe_x21), Release v6.0: Adaptive Margin (ADAPT_MARGIN), Release v6.1: Repository Restructure & STE100 Docs, Release v6.3: Strict v6 Defaults & CI Fix, DUT Configuration & Ablation Matrix

### Community 21 - "Scoreboard Core Logic"
Cohesion: 0.24
Nodes (9): hy_pkt_rec, same_as, hy_sb_core, check_end, err, on_eject, on_hop_header, on_inject (+1 more)

### Community 22 - "UVM Packet Sequence Item"
Cohesion: 0.22
Nodes (9): hy_flit_t, hy_item, convert2string, do_copy, from_flits, same_as, to_flits, uvm_object (+1 more)

### Community 25 - "UVM Inject Driver"
Cohesion: 0.29
Nodes (7): disable, hy_cfg, hy_inject_driver, build_phase, report_phase, uvm_driver, uvm_phase

### Community 27 - "UVM Base Sequences"
Cohesion: 0.38
Nodes (6): hy_item_seq, hy_load_ctl, hy_traffic_seq, pause, uvm_object, uvm_sequence

### Community 29 - "UVM Sink Driver"
Cohesion: 0.33
Nodes (5): hy_cfg, hy_sink_driver, build_phase, uvm_component, uvm_phase

### Community 31 - "UVM Configuration Object"
Cohesion: 0.33
Nodes (5): hy_cfg, convert2string, set_all_sinks, hy_ready_mode_e, uvm_object

### Community 32 - "Throughput & Latency Plots"
Cohesion: 0.40
Nodes (5): HYSTERoC vs. Noxim Normalized Throughput vs. Offered Load Plot, HYSTERoC vs. Noxim Mean Packet Latency vs. Offered Load Plot, Peak Throughput Gain/Loss vs. Own XY Baseline Plot, Same-Simulator Noxim 4x4 Throughput vs. Load Plot, Same-Simulator Noxim 4x4 Mean Packet Delay vs. Load Plot

### Community 33 - "Switching Stability & Trace Plots"
Cohesion: 0.67
Nodes (3): Mode-Switching Instability (Ping-Pong) Comparison Plot, Single-Threshold vs. Dual-Threshold Hysteresis RTL Trace (Uniform rho=0.20), Same-Simulator Noxim 4x4 Mode-Switching Instability Plot

## Knowledge Gaps
- **144 isolated node(s):** `axi_write`, `axi_read`, `packet_sink`, `mode_switch_direct`, `transition_controller` (+139 more)
  These have ≤1 connection - possible missing edges or undocumented components. (Counts symbols only; 282 node(s) total have ≤1 connection when file, concept and rationale nodes are included.)
- **29 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `DECISIONS.md Architecture Decision Log` connect `Frozen Design Decisions (D10-D17)` to `Drain-and-Switch Policy (v1)`, `No-Drain Direct Switch (v2)`, `Hysteresis Core Concepts & README`, `Release History & Changelog`, `AGENTS.md Engineering Rules`?**
  _High betweenness centrality (0.008) - this node is a cross-community bridge._
- **What connects `axi_write`, `axi_read`, `packet_sink` to the rest of the system?**
  _144 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `FPGA Top Wrappers & Testbenches` be split into smaller, more focused modules?**
  _Cohesion score 0.05226480836236934 - nodes in this community are weakly interconnected._
- **Why does `HYSTERoC (Overview & README)` connect `Hysteresis Core Concepts & README` to `Drain-and-Switch Policy (v1)`, `No-Drain Direct Switch (v2)`, `Frozen Design Decisions (D10-D17)`, `Synopsis Report & Literature`, `Release History & Changelog`, `AGENTS.md Engineering Rules`?**
  _High betweenness centrality (0.006) - this node is a cross-community bridge._
- **Should `NoC Architecture & Control Docs` be split into smaller, more focused modules?**
  _Cohesion score 0.057692307692307696 - nodes in this community are weakly interconnected._
- **Why does `HYSTERoC Mini-Project Synopsis Report` connect `Synopsis Report & Literature` to `Hysteresis Core Concepts & README`?**
  _High betweenness centrality (0.003) - this node is a cross-community bridge._
- **Should `Noxim Analysis & Plot Scripts` be split into smaller, more focused modules?**
  _Cohesion score 0.10661268556005399 - nodes in this community are weakly interconnected._