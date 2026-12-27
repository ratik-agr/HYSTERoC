#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <cmath>
#include "Vhy_wrap.h"
#include "verilated.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    uint32_t rate = 4915;
    uint32_t pat = 0;
    uint32_t hot_node = 5;
    uint32_t hot_pct = 64;
    uint32_t warmup = 2000;
    uint32_t measure = 20000;

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--rate") && i + 1 < argc) rate = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--pat") && i + 1 < argc) pat = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--hotnode") && i + 1 < argc) hot_node = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--hotpct") && i + 1 < argc) hot_pct = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--warmup") && i + 1 < argc) warmup = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--measure") && i + 1 < argc) measure = strtoul(argv[++i], nullptr, 10);
    }

    Vhy_wrap* top = new Vhy_wrap;
    top->clk = 0;
    top->rst_n = 0;
    top->gen_enable = 0;
    top->rate = rate;
    top->pattern = pat;
    top->hot_node = hot_node;
    top->hot_pct = hot_pct;
    top->warmup = warmup;
    top->measure = measure;

    for (int i = 0; i < 5; i++) {
        top->clk = 0; top->eval();
        top->clk = 1; top->eval();
    }
    top->rst_n = 1;
    top->gen_enable = 1;

    uint64_t guard = (uint64_t)(warmup + measure) + 5000;
    for (uint64_t c = 0; c < guard && !top->meas_done; c++) {
        top->clk = 0; top->eval();
        top->clk = 1; top->eval();
    }
    // one extra cycle for registered outputs
    top->clk = 0; top->eval();
    top->clk = 1; top->eval();

    double mc = (double)top->meas_cycles;
    double pk = (double)top->w_pkts;
    double thr_agg = (double)top->w_ej_flits / mc;
    double thr_ip = thr_agg / 16.0;
    double avg_tot = (pk > 0) ? (double)top->w_lat_total_sum / pk : 0.0;
    double avg_net = (pk > 0) ? (double)top->w_lat_net_sum / pk : 0.0;
    double std_tot = (pk > 0) ? std::sqrt(std::max(0.0, (double)top->w_lat_total_sq / pk - avg_tot * avg_tot)) : 0.0;

    printf("{\"pkts\":%u,\"ej_flits\":%u,\"inj_flits\":%u,\"meas_cycles\":%u,\"thr_agg\":%.6f,\"thr_ip\":%.6f,"
           "\"avg_lat_tot\":%.4f,\"std_lat_tot\":%.4f,\"max_lat_tot\":%u,\"avg_lat_net\":%.4f,\"max_lat_net\":%u,"
           "\"switches\":%u,\"pp50\":%u,\"pp100\":%u,\"pp200\":%u,\"pp400\":%u,"
           "\"blocked\":%u,\"adapt_cyc\":%u,\"drain_cnt\":%u,\"dropped\":%u,"
           "\"bad\":%u,\"proto_err\":%u,\"alloc_err\":%u,\"drain_to\":%u,\"stall_max\":%u,\"stall_flag\":%u}\n",
           top->w_pkts, top->w_ej_flits, top->w_inj_flits, top->meas_cycles, thr_agg, thr_ip,
           avg_tot, std_tot, top->w_lat_total_max, avg_net, top->w_lat_net_max,
           top->w_switches, top->w_pp0, top->w_pp1, top->w_pp2, top->w_pp3,
           top->w_blocked, top->w_adapt_cycles, top->drain_cnt, top->dropped_sum,
           top->bad_any, top->proto_err_any, top->alloc_err_any, top->drain_timeout, top->stall_max, top->stall_flag);

    delete top;
    return 0;
}
