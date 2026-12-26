#pragma once
#include "ap_int.h"

// Parametros del coprocesador (Tarea 4)
#define N          1024   // elementos por vector
#define BITS_DATO  10     // bits por elemento (sin signo: 0 a 1023)

// Mismos codigos de operacion que en las Tareas 2 y 3
#define OP_EUC 0x13       // distancia euclidiana
#define OP_DOT 0x14       // producto punto

typedef ap_uint<8>                 op_t;
typedef ap_uint<BITS_DATO>         dato_t;       // 10 bits
typedef ap_uint<2 * BITS_DATO>     producto_t;   // 20 bits
typedef ap_uint<2 * BITS_DATO + 10> acum_t;      // 30 bits: 20 + log2(1024)
typedef ap_uint<BITS_DATO + 5>     raiz_t;       // 15 bits: mitad de 30
typedef ap_uint<32>                resultado_t;  // 32 bits, como result_data

// Funcion top: es la que se convierte en el modulo RTL
void processing_core(op_t proc_op,
                     const dato_t A[N],
                     const dato_t B[N],
                     resultado_t *resultado);