#include "processing_core.hpp"
#include <cstdint>
#include <iostream>
#include <random>

static dato_t A[N], B[N];
static int errores = 0, pruebas = 0;

// Referencia independiente del diseno: enteros de 64 bits y busqueda binaria
static uint64_t referencia(int op)
{
    uint64_t suma = 0;
    for (int i = 0; i < N; i++) {
        int64_t a = A[i].to_int(), b = B[i].to_int();
        suma += (op == OP_EUC) ? (a - b) * (a - b) : a * b;
    }
    if (op == OP_DOT) return suma;

    uint64_t lo = 0, hi = 1u << 16;      // mayor r tal que r*r <= suma
    while (hi - lo > 1) {
        uint64_t m = (lo + hi) / 2;
        if (m * m <= suma) lo = m; else hi = m;
    }
    return lo;
}

static void revisar(const char *caso, int op, uint64_t esperado)
{
    resultado_t obtenido = 12345;
    processing_core(op, A, B, &obtenido);
    pruebas++;
    bool ok = (obtenido.to_uint64() == esperado);
    if (!ok) errores++;
    std::cout << (ok ? "PASS " : "FAIL ") << caso << " op=0x" << std::hex << op
              << std::dec << " esperado=" << esperado
              << " obtenido=" << obtenido.to_uint64() << std::endl;
}

static void probar_ambas(const char *caso)
{
    revisar(caso, OP_EUC, referencia(OP_EUC));
    revisar(caso, OP_DOT, referencia(OP_DOT));
}

int main()
{
    for (int i = 0; i < N; i++) { A[i] = 0; B[i] = 0; }
    probar_ambas("ceros");

    A[0] = 3; B[1] = 4;                   // sqrt(3^2 + 4^2) = 5
    revisar("3-4-5", OP_EUC, 5);
    A[1] = 2; B[0] = 10;                  // 3*10 + 2*4 = 38
    revisar("dot a mano", OP_DOT, 38);

    for (int i = 0; i < N; i++) { A[i] = 1023; B[i] = 1023; }
    probar_ambas("todo al maximo");       // maximo de DOT

    for (int i = 0; i < N; i++) { A[i] = 0; B[i] = 1023; }
    probar_ambas("diferencia maxima");    // maximo de EUC, con A < B

    std::mt19937 gen(432);
    for (int t = 0; t < 5; t++) {
        for (int i = 0; i < N; i++) { A[i] = gen() % 1024; B[i] = gen() % 1024; }
        probar_ambas("aleatorio");
    }

    revisar("operacion no soportada", 0x10, 0);

    std::cout << "Pruebas: " << pruebas << "  Errores: " << errores << std::endl;
    return errores;                       // 0 = PASS para Vitis
}