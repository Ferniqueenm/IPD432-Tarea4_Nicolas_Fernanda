
## =====================================================
## IPD432 - TAREA 4
## coprocessor_top - Nexys A7-100T
## =====================================================


## =====================================================
## 1. RELOJ PRINCIPAL - 100 MHz
## =====================================================

set_property -dict { PACKAGE_PIN E3 IOSTANDARD LVCMOS33 } [get_ports {CLK100MHZ}]

## clk_wiz_0.xdc ya declara el reloj de entrada con periodo de 10.000 ns.
## La entrada clk_in1 de esa IP esta conectada a CLK100MHZ en el top.
## Se utiliza esa declaracion; no duplicar create_clock en este archivo.


## =====================================================
## 2. RESET - BOTON CPU_RESETN
## =====================================================

set_property -dict { PACKAGE_PIN C12 IOSTANDARD LVCMOS33 } [get_ports {CPU_RESETN}]


## =====================================================
## 3. COMUNICACION USB-UART
## =====================================================

## RX: Computador -> FPGA
set_property -dict { PACKAGE_PIN C4 IOSTANDARD LVCMOS33 } [get_ports {uart_rx}]

## TX: FPGA -> Computador
set_property -dict { PACKAGE_PIN D4 IOSTANDARD LVCMOS33 } [get_ports {uart_tx}]


## =====================================================
## 4. SALIDAS PMOD JA - OSCILOSCOPIO DIGITAL
## =====================================================

## JA1 - Copia de la senal UART RX
set_property -dict { PACKAGE_PIN C17 IOSTANDARD LVCMOS33 } [get_ports {rx_pmod}]

## JA2 - Copia de la senal UART TX
set_property -dict { PACKAGE_PIN D18 IOSTANDARD LVCMOS33 } [get_ports {tx_pmod}]
## GND del instrumento: JA5 o JA11. JA6 y JA12 son alimentacion, no GND.
## JA1/JA2 solo observan RX/TX; la comunicacion sigue por USB-UART.


## =====================================================
## 5. CLOCKING WIZARD
## =====================================================

## La IP clk_wiz_0 recibe CLK100MHZ.
## Su salida clk_out1 genera el reloj del sistema.
## Vivado deriva automaticamente el reloj generado.
## No se requiere otro create_clock para clk_out1.

## =====================================================
## 6. DISPLAY DECIMAL - NEXYS A7-100T
## Pines del Master XDC oficial de Digilent (Nexys-A7-100T-Master.xdc).
## seg[0..6] = CA..CG; an[0] es el digito derecho. Todo activo bajo.
## https://github.com/Digilent/digilent-xdc/blob/master/Nexys-A7-100T-Master.xdc
## =====================================================

set_property -dict { PACKAGE_PIN T10 IOSTANDARD LVCMOS33 } [get_ports {seg[0]}]
set_property -dict { PACKAGE_PIN R10 IOSTANDARD LVCMOS33 } [get_ports {seg[1]}]
set_property -dict { PACKAGE_PIN K16 IOSTANDARD LVCMOS33 } [get_ports {seg[2]}]
set_property -dict { PACKAGE_PIN K13 IOSTANDARD LVCMOS33 } [get_ports {seg[3]}]
set_property -dict { PACKAGE_PIN P15 IOSTANDARD LVCMOS33 } [get_ports {seg[4]}]
set_property -dict { PACKAGE_PIN T11 IOSTANDARD LVCMOS33 } [get_ports {seg[5]}]
set_property -dict { PACKAGE_PIN L18 IOSTANDARD LVCMOS33 } [get_ports {seg[6]}]
set_property -dict { PACKAGE_PIN H15 IOSTANDARD LVCMOS33 } [get_ports {dp}]
set_property -dict { PACKAGE_PIN J17 IOSTANDARD LVCMOS33 } [get_ports {an[0]}]
set_property -dict { PACKAGE_PIN J18 IOSTANDARD LVCMOS33 } [get_ports {an[1]}]
set_property -dict { PACKAGE_PIN T9  IOSTANDARD LVCMOS33 } [get_ports {an[2]}]
set_property -dict { PACKAGE_PIN J14 IOSTANDARD LVCMOS33 } [get_ports {an[3]}]
set_property -dict { PACKAGE_PIN P14 IOSTANDARD LVCMOS33 } [get_ports {an[4]}]
set_property -dict { PACKAGE_PIN T14 IOSTANDARD LVCMOS33 } [get_ports {an[5]}]
set_property -dict { PACKAGE_PIN K2  IOSTANDARD LVCMOS33 } [get_ports {an[6]}]
set_property -dict { PACKAGE_PIN U13 IOSTANDARD LVCMOS33 } [get_ports {an[7]}]

## =====================================================
## FIN DEL ARCHIVO
## =====================================================

## Entradas asincronas. RX se sincroniza en data_sync y el reset se libera en rst_pipe.
set_false_path -from [get_ports {uart_rx CPU_RESETN}]

## =====================================================
## 7. ESCRITURA DE LAS MEMORIAS ANCHAS
## Direccion y dato quedan estables 3 ciclos antes de la habilitacion (vector_memory.sv).
## =====================================================
set_multicycle_path 3 -setup -from [get_cells -hier -regexp {.*u_mem_[AB]/(waddr_r|wdata_r)_reg.*}]
set_multicycle_path 2 -hold  -from [get_cells -hier -regexp {.*u_mem_[AB]/(waddr_r|wdata_r)_reg.*}]
