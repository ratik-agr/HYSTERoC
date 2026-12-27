# Digilent Nexys A7-100T Implementation

* **Board files to flash**: `board_files/hysteroc_nexys_a7.bit` (plus `impl_timing.rpt`, `impl_utilization.rpt`)
* **Target part**: `xc7a100tcsg324-1` (`80 MHz` via `PLLE2_BASE`, `WNS = +0.041 ns`, `0` failing endpoints)

## Run on Board
1. Program `board_files/hysteroc_nexys_a7.bit` via Vivado Hardware Manager over USB-JTAG.
2. Connect serial terminal (`115200 8N1`) or run:
   ```bash
   python3 read_uart.py --port /dev/ttyUSB1
   ```
3. Controls & LEDs:
   * `SW[1:0]`: pattern (`00`=uniform, `01`=transpose, `10`=complement, `11`=hotspot)
   * `SW[3:2]`: offered load (`00`=0.20, `01`=0.30, `10`=0.45, `11`=0.60)
   * `BTNC` (`N17`): start a new measurement run (`CPU_RESETN` `C12` resets)
   * `LED[3:0]`: `[0]=active_mode`, `[1]=meas_done`, `[2]=meas_en`, `[3]=error` (must stay OFF)

## Rebuild Bitstream
```bash
source /home/rohit-nair/apps/vivado/2026.2/Vivado/settings64.sh
vivado -mode batch -nojournal -nolog -source fpga_implementation/nexys/build_nexys_a7.tcl
```
