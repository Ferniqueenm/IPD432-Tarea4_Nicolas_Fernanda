# IPD432 · Tarea 4 · Coprocesador de vectores con core en HLS

Fernanda Quintana y Nicolás Veneros. Vitis y Vivado 2025.2, placa Nexys4 DDR / Nexys A7-100T (`xc7a100tcsg324-1`).

Calcula la distancia euclidiana (`eucDist`, comando `0x13`) y el producto punto (`dotProd`, comando `0x14`) entre dos vectores de 1024 elementos de 10 bits. El processing core se describe en C++ y el resto del sistema en SystemVerilog.

## Carpetas

| Carpeta | Contenido |
|---|---|
| `hls` | Core en C++, testbench y configuración de Vitis HLS |
| `rtl` | UART, FSM, memorias, display y top. La plantilla de instanciación del core está en `coprocessor_top.sv` |
| `constr` | Pines y restricciones |
| `sim` | Testbench del sistema completo, por los pines de la UART |
| `matlab` | Script de uso desde el computador |
| `scripts` | Generación del core y del proyecto de Vivado |
| `docs` | Figuras de este README |

## Requisitos

- Vitis y Vivado 2025.2, con soporte para Artix-7.
- Matlab con las funciones `serialport` (R2019b o posterior).
- Placa Nexys4 DDR o Nexys A7-100T, conectada por USB.

## Cómo reproducirlo

> Clonar en una ruta **sin espacios**, porque Vitis HLS no los acepta; por ejemplo, `C:\fpga\tarea4`.

Abrir una consola `cmd` en la raíz del repositorio y cargar las herramientas. Si están instaladas en otra carpeta, ajustar las rutas:

```bat
call C:\AMDDesignTools\2025.2\Vitis\settings64.bat
call C:\AMDDesignTools\2025.2\Vivado\settings64.bat
```

1. Generar el RTL del core en `build_hls`:
   ```bat
   scripts\generar_core.bat
   ```
2. Crear el proyecto, implementar y generar el bitstream:
   ```bat
   vivado -mode batch -source scripts/crear_proyecto.tcl -tclargs C:/fpga/t4 bit 1
   vivado -mode batch -source scripts/crear_proyecto.tcl -tclargs C:/fpga/t4_sin_ila bit 0
   ```
   El último número indica si se incluye la ILA: la versión `1` se carga en la placa para medir la latencia y la versión `0` entrega los recursos y el timing del sistema final. Con `crear` en vez de `bit` solo se crea el proyecto. Para simular, abrirlo en Vivado y usar *Run Behavioral Simulation*; al final debe aparecer `PASS: sistema completo`.
3. En Hardware Manager, programar la placa con `coprocessor_top.bit` y `coprocessor_top.ltx` (carpeta `t4.runs/impl_1`, versión con ILA).
4. En Matlab, abrir `matlab/coprocessorTesting.m`, cambiar `COM4` por el puerto de la placa y ejecutar. Debe terminar en `PASS`.

El resultado aparece en Matlab y en el display, en decimal. Si tiene más de 8 dígitos, el display alterna cada 1 s entre los 8 dígitos bajos y los altos, estos últimos marcados con una `H`.

Tiempo de síntesis a bitstream: 27 min para la versión sin ILA.

## Configuración del core

| Decisión | Motivo |
|---|---|
| `UNROLL` 128 y `PIPELINE II=1` | 128 elementos por ciclo; duplicar de nuevo ahorraría cerca de 4 ciclos y excedería los DSP |
| `ARRAY_RESHAPE cyclic` 128 | Entrega los 128 elementos consecutivos en una sola palabra de 1280 bits |
| Unroll completo de la raíz (15 bits) | HLS ubica los registros; evita el cuello de botella de un bit por ciclo |
| `BIND_OP mul impl=dsp` | Los multiplicadores en LUT limitaban el reloj de 5 ns |
| Reloj de 5 ns | A 4 ns la raíz requiere el doble de ciclos y el tiempo total aumenta |

### Volver a la versión base

El código de `hls` es la versión final. La versión base, de un elemento por ciclo y sin directivas, se obtiene con los cambios marcados como `[BASE]` en `processing_core.cpp` y `hls_config.cfg`; los pasos están al final del `.cpp`.

| Versión | Ciclos | Latencia | DSP | FF | LUT |
|---|---|---|---|---|---|
| Base, 10 ns | 1050 | 10500 ns | 1 | 194 | 513 |
| Final, 5 ns | 37 | 185 ns | 128 | 6226 | 13583 |

Son estimaciones de C Synthesis. La base se usa solo en Vitis HLS, porque sus puertos de memoria no calzan con el sistema de `rtl`.

## Métricas

| Métrica | eucDist | dotProd | Origen |
|---|---|---|---|
| Latencia estimada, peor caso | 37 ciclos, 185 ns | | C Synthesis |
| Latencia | 35 ciclos, 175 ns | 20 ciclos, 100 ns | Cosimulación y simulación del sistema |
| Latencia en la placa | 35 ciclos, 175 ns | 20 ciclos, 100 ns | ILA, de `ap_start` a `ap_done` |
| Throughput máximo del core | 5,6 M operaciones/s | 9,5 M operaciones/s | 1 / intervalo de cosimulación (36 y 21 ciclos) |

Sistema final, **sin ILA**: 200 MHz, WNS +0,023 ns, WHS +0,044 ns, 0,545 W estimados.

| Recurso | Usado | Disponible | Uso |
|---|---|---|---|
| LUT | 7302 | 63400 | 11,5 % |
| FF | 9515 | 126800 | 7,5 % |
| DSP | 128 | 240 | 53,3 % |
| BRAM | 1 | 135 | 0,7 % |

La versión con ILA también cumple 200 MHz (WNS +0,034 ns). La instrumentación agrega 1380 LUT, 2584 FF y 2,5 BRAM.

## Medir la latencia con el ILA

1. En el ILA, usar como disparo `ap_start` = flanco de subida (`R`) y presionar *Run Trigger*.
2. Ejecutar una operación desde Matlab.
3. Contar los ciclos entre la subida de `ap_start` y `ap_done`. La sonda `ciclos_core` entrega el mismo número en decimal sin signo; se espera 35 para `eucDist` y 20 para `dotProd`.

![Latencia medida con la ILA](docs/ila_latencia.png)

## Arquitectura base

Core sin directivas, que procesa un elemento por ciclo. Es la referencia de la exploración.

![Processing core base](docs/core_base.png)
