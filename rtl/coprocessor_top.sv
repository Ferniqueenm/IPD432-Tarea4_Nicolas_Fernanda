`timescale 1ns / 1ps
// Coprocesador de la Tarea 4: UART, FSM y display en RTL; processing core en HLS.
// CLK_HZ debe coincidir con la salida de clk_wiz_0 (scripts/crear_proyecto.tcl).
module coprocessor_top #(
    parameter int CLK_HZ         = 200_000_000,
    parameter int UART_BAUD_RATE = 115_200,
    parameter int F              = 128,        // elementos por palabra, igual que ELEM_POR_CICLO en HLS
    parameter bit INCLUDE_ILA    = 1'b1
) (
    input  logic       CLK100MHZ,
    input  logic       CPU_RESETN,
    input  logic       uart_rx,
    output logic       uart_tx,
    output logic       rx_pmod,
    output logic       tx_pmod,
    output logic [6:0] seg,
    output logic [7:0] an,
    output logic       dp
);
    localparam int AW = $clog2(1024/F);

    // ---------------- Reloj y reset ----------------
    logic clk_system, clk_locked, reset_async, reset_system;
    (* ASYNC_REG = "TRUE" *) logic [1:0] rst_pipe;

    clk_wiz_0 u_clk_wiz (
        .clk_in1(CLK100MHZ), .reset(~CPU_RESETN),
        .clk_out1(clk_system), .locked(clk_locked)
    );
    assign reset_async = (~CPU_RESETN) | (~clk_locked);
    always_ff @(posedge clk_system or posedge reset_async)
        if (reset_async) rst_pipe <= 2'b11;
        else             rst_pipe <= {rst_pipe[0], 1'b0};
    assign reset_system = rst_pipe[1];

    // ---------------- Senales ----------------
    logic [7:0]  rx_data, uart_tx_data;
    logic        rx_ready, uart_tx_start, uart_tx_busy;
    logic        start_write, start_read, write_rx_enable, write_done, read_done;
    logic        bram_sel, ack, nak_tx_done, proc_error;
    logic        start_proc, proc_done, proc_tx_done;
    logic [10:0] vector_length;
    logic [7:0]  proc_op;

    logic [9:0]  write_addr, read_addr;
    logic [10:0] write_din, read_dout;
    logic        write_we, read_en;
    logic [9:0]  rd_data_A, rd_data_B;

    logic [7:0]  read_tx_data, proc_tx_data;
    logic        read_tx_valid, read_tx_ready, read_tx_idle;
    logic        proc_tx_valid, proc_tx_ready, proc_byte_done;

    logic        ap_start, ap_done, ap_idle, ap_ready, resultado_vld;
    logic [31:0] resultado, result_data;
    logic        result_valid, result_ready;
    logic [15:0] ciclos_actual, ciclos_core;
    logic [AW-1:0]   A_address0, B_address0;
    logic            A_ce0, B_ce0;
    logic [10*F-1:0] A_q0, B_q0;

    // ---------------- Comunicacion (Tarea 3) ----------------
    uart_basic #(.CLK_FREQUENCY(CLK_HZ), .BAUD_RATE(UART_BAUD_RATE)) u_uart (
        .clk(clk_system), .reset(reset_system),
        .rx(uart_rx), .rx_data(rx_data), .rx_ready(rx_ready),
        .tx(uart_tx), .tx_start(uart_tx_start), .tx_data(uart_tx_data), .tx_busy(uart_tx_busy)
    );

    FSM_command_ctrl u_command (
        .clk(clk_system), .rst(reset_system),
        .rx_data(rx_data), .rx_ready(rx_ready),
        .write_done(write_done), .read_done(read_done),
        .proc_done(proc_done), .proc_tx_done(proc_tx_done), .nak_tx_done(nak_tx_done),
        .start_write(start_write), .start_read(start_read), .write_rx_enable(write_rx_enable),
        .ack(ack), .bram_sel(bram_sel), .vector_length(vector_length),
        .start_proc(start_proc), .proc_op(proc_op), .proc_error(proc_error)
    );

    FSM_write u_write (
        .clk(clk_system), .rst(reset_system),
        .start_write(start_write), .write_rx_enable(write_rx_enable),
        .rx_ready(rx_ready), .rx_data(rx_data), .vector_length(vector_length),
        .bram_addr(write_addr), .bram_din(write_din), .bram_we(write_we), .write_done(write_done)
    );

    FSM_read u_read (
        .clk(clk_system), .rst(reset_system),
        .start_read(start_read), .vector_length(vector_length), .bram_dout(read_dout),
        .tx_ready(read_tx_ready), .tx_busy(~read_tx_idle),
        .bram_addr(read_addr), .bram_en(read_en),
        .tx_data(read_tx_data), .tx_valid(read_tx_valid), .read_done(read_done)
    );

    send_TX u_send_tx (
        .clk(clk_system), .rst(reset_system), .ack(ack), .proc_error(proc_error),
        .read_tx_valid(read_tx_valid), .read_tx_data(read_tx_data),
        .proc_tx_valid(proc_tx_valid), .proc_tx_data(proc_tx_data),
        .uart_tx_busy(uart_tx_busy),
        .read_tx_ready(read_tx_ready), .read_tx_idle(read_tx_idle), .proc_tx_ready(proc_tx_ready),
        .tx_byte_done(), .proc_byte_done(proc_byte_done), .nak_tx_done(nak_tx_done),
        .uart_tx_start(uart_tx_start), .uart_tx_data(uart_tx_data)
    );

    // ---------------- Memorias de palabra ancha ----------------
    vector_memory #(.F(F)) u_mem_A (
        .clk(clk_system), .we(write_we && !bram_sel), .waddr(write_addr), .wdata(write_din[9:0]),
        .core_en(A_ce0), .core_addr(A_address0), .core_data(A_q0),
        .rd_en(read_en), .rd_addr(read_addr), .rd_data(rd_data_A)
    );
    vector_memory #(.F(F)) u_mem_B (
        .clk(clk_system), .we(write_we && bram_sel), .waddr(write_addr), .wdata(write_din[9:0]),
        .core_en(B_ce0), .core_addr(B_address0), .core_data(B_q0),
        .rd_en(read_en), .rd_addr(read_addr), .rd_data(rd_data_B)
    );
    assign read_dout = {1'b0, bram_sel ? rd_data_B : rd_data_A};

    // ---------------- Processing core generado por Vitis HLS ----------------
    // Plantilla de instanciacion del modulo processing_core (hls/processing_core.cpp)
    processing_core u_core (
        .ap_clk           (clk_system),
        .ap_rst           (reset_system),
        .ap_start         (ap_start),
        .ap_done          (ap_done),
        .ap_idle          (ap_idle),
        .ap_ready         (ap_ready),
        .proc_op          (proc_op),
        .A_address0       (A_address0),
        .A_ce0            (A_ce0),
        .A_q0             (A_q0),
        .B_address0       (B_address0),
        .B_ce0            (B_ce0),
        .B_q0             (B_q0),
        .resultado        (resultado),
        .resultado_ap_vld (resultado_vld)
    );

    hls_core_ctrl u_core_ctrl (
        .clk(clk_system), .rst(reset_system), .start_proc(start_proc),
        .ap_start(ap_start), .ap_done(ap_done), .ap_ready(ap_ready),
        .resultado(resultado), .resultado_vld(resultado_vld),
        .result_ready(result_ready), .result_data(result_data), .result_valid(result_valid),
        .proc_done(proc_done), .ciclos_actual(ciclos_actual), .ciclos_core(ciclos_core)
    );

    // ---------------- Envio del resultado y display ----------------
    proc_serializer u_proc_serializer (
        .clk(clk_system), .rst(reset_system), .start_proc(start_proc), .proc_op(proc_op),
        .result_data(result_data), .result_valid(result_valid), .result_ready(result_ready),
        .result_last(1'b1), .tx_data(proc_tx_data), .tx_valid(proc_tx_valid),
        .tx_ready(proc_tx_ready), .tx_byte_done(proc_byte_done),
        .proc_tx_done(proc_tx_done), .protocol_error()
    );

    // Decimal; si supera 8 digitos alterna dos paginas (la alta lleva una H)
    seven_segment_controller #(.DIGIT_CYCLES(CLK_HZ/1000), .PAGE_CYCLES(CLK_HZ)) u_display (
        .clk(clk_system), .rst(reset_system), .result_data(result_data),
        .capture_result(proc_done), .clear_display(1'b0),
        .seg(seg), .an(an), .dp(dp)
    );

    // ---------------- ILA: latencia del core ----------------
    if (INCLUDE_ILA) begin : g_ila
        ila_0 u_ila (
            .clk(clk_system),
            .probe0(ap_start), .probe1(ap_done), .probe2(resultado_vld), .probe3(result_valid),
            .probe4(proc_op), .probe5(resultado), .probe6(ciclos_actual), .probe7(ciclos_core)
        );
    end

    assign rx_pmod = uart_rx;
    assign tx_pmod = uart_tx;
endmodule
