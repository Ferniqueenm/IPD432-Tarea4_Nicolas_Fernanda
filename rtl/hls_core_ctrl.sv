`timescale 1ns / 1ps
// Adapta el pulso start_proc al protocolo ap_ctrl_hs del core HLS y guarda el
// resultado hasta que el serializador lo recibe. Tambien mide la latencia del core.
module hls_core_ctrl (
    input  logic        clk,
    input  logic        rst,
    input  logic        start_proc,
    // Core HLS
    output logic        ap_start,
    input  logic        ap_done,
    input  logic        ap_ready,
    input  logic [31:0] resultado,
    input  logic        resultado_vld,
    // Serializador y display
    input  logic        result_ready,
    output logic [31:0] result_data,
    output logic        result_valid,
    output logic        proc_done,
    // Ciclos entre ap_start y ap_done de la ultima operacion
    output logic [15:0] ciclos_actual,
    output logic [15:0] ciclos_core
);
    assign proc_done = result_valid && result_ready;

    always_ff @(posedge clk) begin
        if (rst) begin
            ap_start      <= 1'b0;
            result_valid  <= 1'b0;
            result_data   <= '0;
            ciclos_actual <= '0;
            ciclos_core   <= '0;
        end else begin
            // ap_start debe mantenerse en alto hasta ap_ready
            if (start_proc)    ap_start <= 1'b1;
            else if (ap_ready) ap_start <= 1'b0;

            ciclos_actual <= ap_start ? ciclos_actual + 1'b1 : '0;
            if (ap_start && ap_done) ciclos_core <= ciclos_actual;

            if (resultado_vld) begin
                result_data  <= resultado;
                result_valid <= 1'b1;
            end else if (proc_done)
                result_valid <= 1'b0;
        end
    end
endmodule
