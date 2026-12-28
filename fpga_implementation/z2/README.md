# TUL PYNQ-Z2 Implementation

* **Target part**: `xc7z020clg400-1`
* **Dual-mode button overlay** (`board_files/dual_p1p_p4/`):
  * `hysteroc_0` = **`p1p_nodrain_v6`** (`SWITCH_POLICY=1, DUAL=1, USE_EWMA=1, DET_VARIANT=2, ADAPT_MARGIN=2`)
  * `hysteroc_1` = **`p4_conv_hybrid`** (`SWITCH_POLICY=0, DUAL=0, USE_EWMA=0, DET_VARIANT=0, ADAPT_MARGIN=0, THRESH_SINGLE=128`)
  * Default clock: **`70 MHz`** `PS7 FCLK_CLK0`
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
   scp board_files/dual_p1p_p4/hysteroc_pynq_z2.bit board_files/dual_p1p_p4/hysteroc_pynq_z2.hwh run_pynq_overlay.py xilinx@<pynq-ip>:~/hysteroc/
   ```
2. On the PYNQ-Z2:
   ```bash
   cd ~/hysteroc
   sudo python3 run_pynq_overlay.py --bit hysteroc_pynq_z2.bit --btn-mode --csv-dir ./results
   ```
3. LEDs (`LD0`–`LD3`) follow whichever core is currently running (or most recently ran): `[0]=active_mode`, `[1]=meas_done`, `[2]=meas_en`, `[3]=error` (must stay OFF; console prints `Err=0`).

## Rebuild Dual Bitstream + `.hwh`
```bash
source /home/ratik/Xilinx/2026.1/settings64.sh
vivado -mode batch -nojournal -nolog -source fpga_implementation/z2/build_pynq_z2.tcl
```
Optional args: `-tclargs [out_subdir] [fclk_mhz]` (defaults: `dual_p1p_p4`, `70.0`).
