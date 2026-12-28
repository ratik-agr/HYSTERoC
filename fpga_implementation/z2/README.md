# TUL PYNQ-Z2 Implementation

* **Target part**: `xc7z020clg400-1`
* **Dual-mode button overlay** (`board_files/dual_p1p_p4/`, built with Vivado `2026.2`):
  * `hysteroc_0` = **`p1p_nodrain_v6`** (`SWITCH_POLICY=1, DUAL=1, USE_EWMA=1, DET_VARIANT=2, ADAPT_MARGIN=2`)
  * `hysteroc_1` = **`p4_conv_hybrid`** (`SWITCH_POLICY=0, DUAL=0, USE_EWMA=0, DET_VARIANT=0, ADAPT_MARGIN=0, THRESH_SINGLE=128`)
  * Clock: **`70 MHz`** `PS7 FCLK_CLK0`
  * Timing ([impl_timing.rpt](board_files/dual_p1p_p4/impl_timing.rpt)): **`WNS = +0.201 ns`**, **`TNS = 0.000 ns`** (`0` failing of `61,481` endpoints), **`WHS = +0.013 ns`**
  * Utilization ([impl_utilization.rpt](board_files/dual_p1p_p4/impl_utilization.rpt)): **`28,679 / 53,200` LUTs (`53.91%`)**, **`17,157 / 106,400` FFs (`16.13%`)**, `0` BRAM, `0` DSP, `8` IOB (`4` LEDs + `4` buttons)
* **Legacy single-mode overlay**: preserved in `board_files/hysteroc_pynq_z2.{bit,hwh}` (`p1p_nodrain_v6`, `80 MHz`).

## Button Mapping (`--btn-mode`)
| Button | Pin | Action |
|---|---|---|
| `BTN0` | `D19` | Run `p1p_nodrain_v6` sweep & print table |
| `BTN1` | `D20` | Run `p4_conv_hybrid` sweep & print table |
| `BTN2` | `L20` | Run both sweeps & print comparison table |
| `BTN3` | `L19` | Exit button loop |

## Run on Board
1. Copy the dual bitstream, `.hwh`, and script into one folder on the PYNQ-Z2:
   ```bash
   ssh xilinx@192.168.2.99 "mkdir -p ~/hysteroc"
   scp board_files/dual_p1p_p4/hysteroc_pynq_z2.bit board_files/dual_p1p_p4/hysteroc_pynq_z2.hwh run_pynq_overlay.py xilinx@192.168.2.99:~/hysteroc/
   ```
2. Launch the live button-triggered runner (source `pynq_venv` + `xrt_setup` and use `-u` for unbuffered live output; default password `xilinx`):
   ```bash
   ssh -t xilinx@192.168.2.99 "bash -lc 'source /etc/profile.d/pynq_venv.sh; source /etc/profile.d/xrt_setup.sh; cd ~/hysteroc; sudo -E /usr/local/share/pynq-venv/bin/python3 -u run_pynq_overlay.py --bit hysteroc_pynq_z2.bit --btn-mode --csv-dir ./results | tee -a ./results/button_runs.log'"
   ```
3. LEDs (`LD0`–`LD3`) follow whichever core is currently running (or most recently ran): `[0]=active_mode`, `[1]=meas_done`, `[2]=meas_en`, `[3]=error` (must stay OFF; console prints `Err=0`).

## On-Board Hardware Results (`70 MHz`, `warmup=2000`, `measure=40000`)
All **32** points across both cores completed with **`Err = 0`**.

Saved logs and raw CSVs:
* [results/p1p_nodrain_v6.log](results/p1p_nodrain_v6.log) · [results/p1p_nodrain_v6_20261208_161955.csv](results/p1p_nodrain_v6_20261208_161955.csv)
* [results/p4_conv_hybrid.log](results/p4_conv_hybrid.log) · [results/p4_conv_hybrid_20261208_161955.csv](results/p4_conv_hybrid_20261208_161955.csv)
* [results/comparison.log](results/comparison.log)

### `p1p_nodrain_v6`
```text
Pattern      Load    Tput   TotLat   NetLat     Sw   PP50    Blk    Drop  Err
--------------------------------------------------------------------------------
uniform      0.20   0.199    10.36     7.70    747    514      0       0    0
uniform      0.30   0.299    11.93     8.70    751    493      0      27    0
uniform      0.45   0.443    18.09    12.39      6      3      0    1380    0
uniform      0.60   0.498    36.45    20.63      0      0      0   24419    0
transpose    0.20   0.150    11.16     8.49    853    604      0       0    0
transpose    0.30   0.224    12.93     9.62    848    600      0      13    0
transpose    0.45   0.333    18.69    12.91     26     13      0     854    0
transpose    0.60   0.406    30.08    17.77      0      0      0   10658    0
complement   0.20   0.199    12.11     9.45    958    692      0       0    0
complement   0.30   0.299    15.49    12.04    140     75      0      35    0
complement   0.45   0.422    34.01    22.78      0      0      0    6255    0
complement   0.60   0.484    47.30    27.54      0      0      0   27359    0
hotspot      0.20   0.198    17.97    13.89    490    322      0     320    0
hotspot      0.30   0.227    71.53    41.45      0      0      0   17601    0
hotspot      0.45   0.238    92.36    46.74      0      0      0   50429    0
hotspot      0.60   0.246    99.47    47.59      0      0      0   84435    0
```

### `p4_conv_hybrid`
```text
Pattern      Load    Tput   TotLat   NetLat     Sw   PP50    Blk    Drop  Err
--------------------------------------------------------------------------------
uniform      0.20   0.192    32.76     8.83   1763   1762  31132    1748    0
uniform      0.30   0.228    54.60     9.59   1578   1577  32106   17256    0
uniform      0.45   0.231    67.95     9.79   1539   1538  32301   52360    0
uniform      0.60   0.231    72.01     9.76   1541   1540  32296   88160    0
transpose    0.20   0.143    36.42     9.65   1667   1666  31643    1702    0
transpose    0.30   0.168    57.72    10.52   1541   1540  32297   13699    0
transpose    0.45   0.173    68.88    10.66   1538   1537  32310   39341    0
transpose    0.60   0.173    73.03    10.67   1539   1538  32307   66368    0
complement   0.20   0.187    42.52    11.72   1555   1554  32223    2971    0
complement   0.30   0.214    63.89    12.59   1465   1464  32677   20226    0
complement   0.45   0.218    75.29    12.70   1455   1454  32727   55637    0
complement   0.60   0.218    79.13    12.71   1455   1454  32727   91431    0
hotspot      0.20   0.167    62.41    11.56   1234   1148  33826    7997    0
hotspot      0.30   0.170    86.80    12.32   1142   1001  34292   31019    0
hotspot      0.45   0.171    95.47    12.25   1142   1006  34285   66609    0
hotspot      0.60   0.172    98.57    12.27   1145   1010  34277  102616    0
```

### Comparison: `p1p_nodrain_v6` vs `p4_conv_hybrid`
```text
Pattern      Load  Tp_p1p   Tp_p4  Lat_p1p   Lat_p4  Sw_p1p   Sw_p4  PP_p1p   PP_p4 Blk_p1p  Blk_p4
------------------------------------------------------------------------------------------------------
uniform      0.20   0.199   0.192     7.70     8.83     747    1763     514    1762       0   31132
uniform      0.30   0.299   0.228     8.70     9.59     751    1578     493    1577       0   32106
uniform      0.45   0.443   0.231    12.39     9.79       6    1539       3    1538       0   32301
uniform      0.60   0.498   0.231    20.63     9.76       0    1541       0    1540       0   32296
transpose    0.20   0.150   0.143     8.49     9.65     853    1667     604    1666       0   31643
transpose    0.30   0.224   0.168     9.62    10.52     848    1541     600    1540       0   32297
transpose    0.45   0.333   0.173    12.91    10.66      26    1538      13    1537       0   32310
transpose    0.60   0.406   0.173    17.77    10.67       0    1539       0    1538       0   32307
complement   0.20   0.199   0.187     9.45    11.72     958    1555     692    1554       0   32223
complement   0.30   0.299   0.214    12.04    12.59     140    1465      75    1464       0   32677
complement   0.45   0.422   0.218    22.78    12.70       0    1455       0    1454       0   32727
complement   0.60   0.484   0.218    27.54    12.71       0    1455       0    1454       0   32727
hotspot      0.20   0.198   0.167    13.89    11.56     490    1234     322    1148       0   33826
hotspot      0.30   0.227   0.170    41.45    12.32       0    1142       0    1001       0   34292
hotspot      0.45   0.238   0.171    46.74    12.25       0    1142       0    1006       0   34285
hotspot      0.60   0.246   0.172    47.59    12.27       0    1145       0    1010       0   34277
```

## Rebuild Dual Bitstream + `.hwh`
```bash
source <vivado-install>/settings64.sh
vivado -mode batch -nojournal -nolog -source fpga_implementation/z2/build_pynq_z2.tcl
```
Optional args: `-tclargs [out_subdir] [fclk_mhz]` (defaults: `dual_p1p_p4`, `70.0`).
