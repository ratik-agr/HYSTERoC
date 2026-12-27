#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include "Vhy_trace_wrap.h"
#include "verilated.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    uint32_t rate = 4915, pat = 0, warmup = 2000, cycles = 800;
    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--rate") && i + 1 < argc) rate = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--pat") && i + 1 < argc) pat = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--warmup") && i + 1 < argc) warmup = strtoul(argv[++i], nullptr, 10);
        else if (!strcmp(argv[i], "--cycles") && i + 1 < argc) cycles = strtoul(argv[++i], nullptr, 10);
    }

    Vhy_trace_wrap* top = new Vhy_trace_wrap;
    top->clk = 0; top->rst_n = 0; top->gen_enable = 0;
    top->rate = rate; top->pattern = pat;
    for (int i = 0; i < 5; i++) { top->clk = 0; top->eval(); top->clk = 1; top->eval(); }
    top->rst_n = 1; top->gen_enable = 1;

    printf("cycle,global_raw,global_ewma,req_mode,active_mode,mode_switch,ej_flits\n");
    int prev_mode = top->active_mode;
    for (uint32_t c = 0; c < warmup + cycles; c++) {
        top->clk = 0; top->eval();
        top->clk = 1; top->eval();
        int m = top->active_mode;
        int sw = (m != prev_mode) ? 1 : 0;
        prev_mode = m;
        if (c >= warmup) {
            int ej = __builtin_popcount(top->ej_xfer_vec);
            printf("%u,%u,%u,%u,%u,%d,%d\n",
                   c - warmup, top->global_raw, top->global_congestion,
                   top->req_mode, m, sw, ej);
        }
    }
    delete top;
    return 0;
}
