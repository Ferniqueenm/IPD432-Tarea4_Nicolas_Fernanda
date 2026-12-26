#include "processing_core.hpp"
// ==================================================================
// VERSION FINAL, la implementada en la placa: 128 elementos por ciclo,
// unroll completo de la raiz, multiplicadores en DSP y reloj de 5 ns.
// VERSION BASE: cambiar las lineas marcadas con [BASE] (pasos al final).
// ==================================================================

// Elementos de cada vector que se procesan en paralelo.
// Debe coincidir con el parametro F de rtl/coprocessor_top.sv
static const int ELEM_POR_CICLO = 128;

// Bits de la raiz: total y cuantos se calculan por vuelta de LOOP_RAIZ
static const int BITS_RAIZ      = 15;
static const int BITS_POR_CICLO = 15;     // [BASE 1] comentar
// static const int BITS_POR_CICLO = 1;   // [BASE 1] descomentar

// ------------------------------------------------------------------
// 1) Termino de un elemento.  EUC: |a-b| * |a-b|      DOT: a * b
//    La operacion solo elige los operandos: el multiplicador es comun.
// ------------------------------------------------------------------

static producto_t calcular_termino(op_t op, dato_t a, dato_t b)
{
    dato_t mult_a, mult_b;

    if (op == OP_EUC) {
        dato_t dif_abs;
        if (a >= b) dif_abs = a - b;
        else        dif_abs = b - a;
        mult_a = dif_abs;
        mult_b = dif_abs;
    } else {
        mult_a = a;
        mult_b = b;
    }
    producto_t producto = mult_a * mult_b;
    // Todos los multiplicadores en DSP: por defecto HLS deja la mitad en
    // LUT, y su retardo limita el reloj de 5 ns
    #pragma HLS BIND_OP variable=producto op=mul impl=dsp      // [BASE 2] comentar

    return producto;
}

// ------------------------------------------------------------------
// 2) Recorre los vectores y acumula los terminos.
//    Con UNROLL 128 basta con 8 lecturas para los 1024 elementos.
// ------------------------------------------------------------------
static acum_t acumular_vectores(op_t op, const dato_t A[N], const dato_t B[N])
{
    acum_t acumulador = 0;

    LOOP_VECTOR: for (int i = 0; i < N; i++) {
        #pragma HLS PIPELINE II=1                              // [BASE 3] comentar
        #pragma HLS UNROLL factor=ELEM_POR_CICLO               // [BASE 3] comentar
        acumulador += calcular_termino(op, A[i], B[i]);
    }
    return acumulador;
}

// ------------------------------------------------------------------
// 3) Raiz cuadrada entera (parte entera), metodo restoring.
//    LOOP_BITS obtiene un bit de la raiz por vuelta, desde el mas
//    significativo, usando dos bits del radicando.
//
//    Version final: BITS_POR_CICLO = 15 y UNROLL. LOOP_RAIZ da una sola
//    vuelta con los 15 bits y HLS decide donde ubicar los registros.
//    Version base: BITS_POR_CICLO = 1. LOOP_RAIZ da 15 vueltas y cada
//    una calcula un bit.
//
//    Alternativas evaluadas y descartadas, con 128 elementos y 10 ns:
//      2 o 3 bits por ciclo: no cumplen el periodo estimado por HLS.
//      hls::sqrt: redondea en vez de truncar y, ya corregida, es mas
//      lenta y usa mas recursos.
//    El detalle de la exploracion esta en el informe.
// ------------------------------------------------------------------


static raiz_t calcular_raiz(acum_t radicando)
{
    ap_uint<32> rad   = radicando;
    raiz_t      raiz  = 0;
    ap_uint<17> resto = 0;

    LOOP_RAIZ: for (int k = BITS_RAIZ - 1; k >= 0; k -= BITS_POR_CICLO) {
        #pragma HLS PIPELINE II=1                              // [BASE 4] comentar
        LOOP_BITS: for (int b = 0; b < BITS_POR_CICLO; b++) {
            #pragma HLS UNROLL                                 // [BASE 4] comentar
            ap_uint<2>  par    = (rad >> (2 * (k - b))) & 3;   // siguiente par de bits
            ap_uint<17> prueba = (ap_uint<17>(raiz) << 2) | 1; // {raiz, 01}

            resto = (resto << 2) | par;                        // {resto, par}
            raiz  = raiz << 1;

            if (resto >= prueba) {
                resto = resto - prueba;
                raiz  = raiz | 1;
            }
        }
    }
    return raiz;
}

// ------------------------------------------------------------------
// TOP: elige la operacion segun proc_op. Con ARRAY_RESHAPE, cada
// direccion de memoria entrega ELEM_POR_CICLO elementos (1280 bits).
// ------------------------------------------------------------------
void processing_core(op_t proc_op,
                     const dato_t A[N],
                     const dato_t B[N],
                     resultado_t *resultado)
{

    #pragma HLS ARRAY_RESHAPE variable=A type=cyclic factor=ELEM_POR_CICLO dim=1  // [BASE 5] comentar
    #pragma HLS ARRAY_RESHAPE variable=B type=cyclic factor=ELEM_POR_CICLO dim=1  // [BASE 5] comentar

    resultado_t res = 0;                 // operacion no soportada: entrega 0

    if (proc_op == OP_EUC || proc_op == OP_DOT) {
        acum_t suma = acumular_vectores(proc_op, A, B);

        if (proc_op == OP_EUC) res = calcular_raiz(suma);
        else                   res = suma;
    }
    *resultado = res;
}

// ==================================================================
// COMO OBTENER LA VERSION BASE (un elemento por ciclo, sin directivas)
//
//   [BASE 1] Comentar BITS_POR_CICLO = 15 y descomentar BITS_POR_CICLO = 1
//   [BASE 2] Comentar BIND_OP en calcular_termino
//   [BASE 3] Comentar PIPELINE y UNROLL en LOOP_VECTOR
//   [BASE 4] Comentar PIPELINE en LOOP_RAIZ y UNROLL en LOOP_BITS
//   [BASE 5] Comentar los dos ARRAY_RESHAPE en processing_core
//   [BASE 6] En hls_config.cfg, cambiar clock=5ns por clock=10ns
//
// Resultado de C Synthesis:
//   Base:   1050 ciclos, 10500 ns,   1 DSP,  194 FF,   513 LUT
//   Final:    37 ciclos,   185 ns, 128 DSP, 6226 FF, 13583 LUT
//
// La base es solo una referencia para Vitis HLS: sus memorias entregan
// 10 bits por lectura, por lo que no se conecta al sistema de rtl.
//
// Vitis usa el numero de linea para nombrar senales del RTL. Para regenerar
// un RTL identico al implementado, no agregar ni quitar lineas sobre este
// bloque.
// ==================================================================
