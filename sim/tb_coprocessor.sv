`timescale 1ns / 1ps
// Prueba del sistema completo por los pines de la UART (velocidad acelerada: 16 ciclos por bit).
module tb_coprocessor;
    parameter int CLK_HZ = 200_000_000;
    localparam int  N = 1024;
    localparam real BIT_TIME = 16.0e9 / CLK_HZ;
    logic CLK100MHZ = 0, CPU_RESETN = 0, uart_rx = 1;
    wire uart_tx, rx_pmod, tx_pmod, dp;
    wire [6:0] seg; wire [7:0] an;
    always #5 CLK100MHZ = ~CLK100MHZ;

    coprocessor_top #(.CLK_HZ(CLK_HZ), .UART_BAUD_RATE(CLK_HZ/16), .INCLUDE_ILA(0)) dut (.*);

    int a[N], b[N];
    logic [7:0] rx_bytes [0:20000];
    int recibidos = 0, leidos = 0;

    // Receptor del computador
    initial forever begin
        logic [7:0] v;
        @(negedge uart_tx);
        if (CPU_RESETN && !dut.reset_system) begin
            #(BIT_TIME/2);
            for (int i = 0; i < 8; i++) begin #(BIT_TIME); v[i] = uart_tx; end
            #(BIT_TIME);
            if (uart_tx !== 1) $fatal(1, "Bit de parada invalido");
            rx_bytes[recibidos] = v; recibidos++;
        end
    end

    task automatic enviar(input logic [7:0] v);
        uart_rx = 0; #(BIT_TIME);
        for (int i = 0; i < 8; i++) begin uart_rx = v[i]; #(BIT_TIME); end
        uart_rx = 1; #(BIT_TIME);
    endtask
    task automatic recibir(output logic [7:0] v);
        wait (recibidos > leidos); v = rx_bytes[leidos]; leidos++;
    endtask

    task automatic escribir(input bit banco);
        logic [7:0] r; int v;
        enviar(8'h01); enviar({7'b0, banco}); enviar(8'h04); enviar(8'h00);
        for (int i = 0; i < N; i++) begin
            v = banco ? b[i] : a[i]; enviar(8'(v >> 8)); enviar(8'(v));
        end
        recibir(r); if (r != 8'h06) $fatal(1, "WRITE sin ACK: %h", r);
        #(BIT_TIME*4);
    endtask
    task automatic leer(input bit banco);
        logic [7:0] h, l; int v;
        enviar(8'h02); enviar({7'b0, banco});
        recibir(h); recibir(l); if ({h,l} != N) $fatal(1, "READ largo %0d", {h,l});
        for (int i = 0; i < N; i++) begin
            v = banco ? b[i] : a[i]; recibir(h); recibir(l);
            if ({h,l} != v) $fatal(1, "READ %0d [%0d]: esperado %0d, obtenido %0d", banco, i, v, {h,l});
        end
        #(BIT_TIME*4);
        $display("readVec %s OK", banco ? "B" : "A");
    endtask
    task automatic operar(input logic [7:0] op);
        logic [7:0] x; longint s, esp; logic [31:0] res;
        s = 0;
        for (int i = 0; i < N; i++)
            s += (op == 8'h13) ? longint'(a[i]-b[i])*(a[i]-b[i]) : longint'(a[i])*b[i];
        esp = s;
        if (op == 8'h13) begin esp = 0; while ((esp+1)*(esp+1) <= s) esp++; end
        enviar(op);
        recibir(x); if (x != 0) $fatal(1, "Encabezado %h", x);
        recibir(x); if (x != 1) $fatal(1, "Encabezado %h", x);
        for (int i = 3; i >= 0; i--) begin recibir(x); res[8*i +: 8] = x; end
        if (longint'(res) != esp) $fatal(1, "%s: esperado %0d, obtenido %0d", op==8'h13 ? "eucDist":"dotProd", esp, res);
        repeat (60) @(posedge dut.clk_system);
        for (int d = 0; d < 10; d++) begin   // digitos que muestra el display
            if (dut.u_display.bcd_digits[4*d +: 4] != esp % 10) $fatal(1, "Display: digito %0d incorrecto", d);
            esp = esp / 10;
        end
        #(BIT_TIME*4);
        $display("%s OK: %0d, core en %0d ciclos", op==8'h13 ? "eucDist":"dotProd", res, dut.ciclos_core);
    endtask

    initial begin
        logic [7:0] r;
        #200; CPU_RESETN = 1; wait (dut.clk_locked && !dut.reset_system); #(BIT_TIME*20);
        enviar(8'h13); recibir(r);           // sin vectores cargados debe rechazar
        if (r != 8'h15) $fatal(1, "Se esperaba NAK, llego %h", r);
        $display("NAK sin datos OK"); #(BIT_TIME*4);
        for (int caso = 0; caso < 4; caso++) begin
            for (int i = 0; i < N; i++) case (caso)
                0: begin a[i] = $urandom_range(1023); b[i] = $urandom_range(1023); end
                1: begin a[i] = 1023; b[i] = 1023; end          // punto maximo, 10 digitos
                2: begin a[i] = 1023; b[i] = 0;    end          // distancia maxima
                3: begin a[i] = i;    b[i] = 1023 - i; end      // detecta datos mal ordenados
            endcase
            escribir(0); escribir(1);
            if (caso == 0) begin leer(0); leer(1); end
            operar(8'h13); operar(8'h14);
        end
        $display("PASS: sistema completo"); $finish;
    end
    initial begin #200ms; $fatal(1, "Tiempo agotado"); end
endmodule
