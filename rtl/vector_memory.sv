`timescale 1ns / 1ps
// Memoria de un vector de 1024 x 10 bits con dos organizaciones de los mismos datos:
//  - Palabra ancha: F elementos por direccion para el core HLS. El elemento i queda en
//    la palabra i/F, posicion i%F (coincide con ARRAY_RESHAPE cyclic). Lectura: 1 ciclo.
//  - Copia de un elemento por direccion para el comando readVec. Lectura: 2 ciclos.
// La UART escribe un elemento a la vez, asi que el protocolo no cambia.
module vector_memory #(
    parameter int F = 128
) (
    input  logic                       clk,
    // Escritura desde la UART
    input  logic                       we,
    input  logic [9:0]                 waddr,
    input  logic [9:0]                 wdata,
    // Lectura ancha para el core
    input  logic                       core_en,
    input  logic [$clog2(1024/F)-1:0]  core_addr,
    output logic [10*F-1:0]            core_data,
    // Lectura de un elemento para readVec
    input  logic                       rd_en,
    input  logic [9:0]                 rd_addr,
    output logic [9:0]                 rd_data
);
    localparam int LW = $clog2(F);

    // Escritura en varios ciclos: la UART entrega un elemento cada miles de ciclos, asi
    // que direccion y dato quedan fijos y la habilitacion llega 3 ciclos despues.
    // Permite la restriccion multiciclo de nexys_a7.xdc (fanout hacia F posiciones).
    logic [2:0] we_d;
    logic [9:0] waddr_r, wdata_r;
    always_ff @(posedge clk) begin
        we_d <= {we_d[1:0], we};
        if (we) begin
            waddr_r <= waddr;
            wdata_r <= wdata;
        end
    end

    for (genvar j = 0; j < F; j++) begin : g_pos
        (* ram_style = "distributed" *) logic [9:0] mem [0:1024/F-1];
        logic we_pos;
        always_ff @(posedge clk) begin
            we_pos <= we_d[2] && waddr_r[LW-1:0] == LW'(j);
            if (we_pos)
                mem[waddr_r[9:LW]] <= wdata_r;
            if (core_en)
                core_data[10*j +: 10] <= mem[core_addr];
        end
    end

    (* ram_style = "block" *) logic [9:0] espejo [0:1023];
    logic [9:0] rd_q;
    always_ff @(posedge clk) begin
        if (we_d[2]) espejo[waddr_r] <= wdata_r;
        if (rd_en) rd_q <= espejo[rd_addr];
        rd_data <= rd_q;
    end
endmodule
