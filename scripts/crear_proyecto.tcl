# Crea el proyecto de Vivado del sistema completo.
# Uso, desde la raiz del repositorio:
#   vivado -mode batch -source scripts/crear_proyecto.tcl -tclargs <carpeta_proyecto> <etapa> <ila>
# etapa: crear | sim | bit
# ila: 1 agrega la ILA, para medir latencia en la placa (por defecto)
#      0 la omite, para reportar recursos y timing del sistema final
# Antes hay que generar el core: ver README (carpeta build_hls).
set CLK_MHZ 200.000
set CLK_HZ  200000000

lassign $argv proy etapa ila
if {$proy eq ""}  {set proy ./build_vivado}
if {$etapa eq ""} {set etapa crear}
if {$ila eq ""}   {set ila 1}
set raiz [file normalize [file join [file dirname [info script]] ..]]
set proy [file normalize $proy]
set nom  [file tail $proy]

if {![file exists $proy/$nom.xpr]} {
    create_project $nom $proy -part xc7a100tcsg324-1
    set core [glob -nocomplain $raiz/build_hls/hls/syn/verilog/*]
    if {$core eq ""} {error "Falta generar el core HLS en build_hls (ver README)"}
    import_files -norecurse [concat [glob $raiz/rtl/*] $core]
    import_files -fileset constrs_1 -norecurse $raiz/constr/nexys_a7.xdc
    import_files -fileset sim_1 -norecurse $raiz/sim/tb_coprocessor.sv

    create_ip -name clk_wiz -vendor xilinx.com -library ip -module_name clk_wiz_0
    set_property -dict [list CONFIG.PRIM_IN_FREQ 100.000 \
        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ $CLK_MHZ CONFIG.RESET_TYPE ACTIVE_HIGH] [get_ips clk_wiz_0]
    if {$ila} {
        create_ip -name ila -vendor xilinx.com -library ip -module_name ila_0
        set_property -dict [list CONFIG.C_NUM_OF_PROBES 8 CONFIG.C_DATA_DEPTH 1024 \
            CONFIG.C_INPUT_PIPE_STAGES 2 \
            CONFIG.C_PROBE4_WIDTH 8 CONFIG.C_PROBE5_WIDTH 32 \
            CONFIG.C_PROBE6_WIDTH 16 CONFIG.C_PROBE7_WIDTH 16] [get_ips ila_0]
    }
    generate_target all [get_ips]

    set_property generic "CLK_HZ=$CLK_HZ INCLUDE_ILA=$ila" [get_filesets sources_1]
    set_property top coprocessor_top [get_filesets sources_1]
    set_property top tb_coprocessor [get_filesets sim_1]
    set_property generic "CLK_HZ=$CLK_HZ" [get_filesets sim_1]
    set_property xsim.simulate.runtime all [get_filesets sim_1]
    update_compile_order -fileset sources_1
    update_compile_order -fileset sim_1
} else {
    open_project $proy/$nom.xpr
}

if {$etapa eq "sim"} {
    launch_simulation
    close_sim
}
if {$etapa eq "bit"} {
    set_property strategy Performance_ExplorePostRoutePhysOpt [get_runs impl_1]
    set t0 [clock seconds]
    launch_runs impl_1 -to_step write_bitstream -jobs 4
    wait_on_run impl_1
    puts "TIEMPO sintesis a bitstream: [expr {[clock seconds]-$t0}] s"
    puts "ESTADO: [get_property STATUS [get_runs impl_1]]"
    open_run impl_1
    file mkdir $proy/reportes
    report_timing_summary -file $proy/reportes/timing.rpt
    report_timing -max_paths 10 -file $proy/reportes/ruta_critica.rpt
    report_utilization -hierarchical -file $proy/reportes/recursos_jerarquia.rpt
    report_utilization -file $proy/reportes/recursos.rpt
    report_power -file $proy/reportes/potencia.rpt
    puts "RESULTADO WNS=[get_property SLACK [get_timing_paths -setup]] WHS=[get_property SLACK [get_timing_paths -hold]]"
}
close_project
