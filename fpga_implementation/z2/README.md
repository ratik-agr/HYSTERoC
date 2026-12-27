# TUL PYNQ-Z2 Implementation

* **Board files to deploy**: Everything inside `board_files/`:
  * `board_files/hysteroc_pynq_z2.bit`
  * `board_files/hysteroc_pynq_z2.hwh`
  * `board_files/run_pynq_overlay.py`
* **Target part**: `xc7z020clg400-1` (`80 MHz` `PS7 FCLK_CLK0`, `WNS = +0.036 ns`, `0` failing endpoints)

## Run on Board
1. Copy all files from `board_files/` into one folder on the PYNQ-Z2:
   ```bash
   scp board_files/hysteroc_pynq_z2.bit board_files/hysteroc_pynq_z2.hwh board_files/run_pynq_overlay.py xilinx@<pynq-ip>:~/hysteroc/
   ```
2. On the PYNQ-Z2:
   ```bash
   cd ~/hysteroc
   sudo python3 run_pynq_overlay.py --bit hysteroc_pynq_z2.bit --warmup 2000 --measure 40000
   ```
3. LEDs (`LD0`–`LD3`): `[0]=active_mode`, `[1]=meas_done`, `[2]=meas_en`, `[3]=error` (must stay OFF; console prints `Err=0`).

## Rebuild Bitstream + `.hwh`
```bash
source /home/rohit-nair/apps/vivado/2026.2/Vivado/settings64.sh
vivado -mode batch -nojournal -nolog -source fpga_implementation/z2/build_pynq_z2.tcl
```
