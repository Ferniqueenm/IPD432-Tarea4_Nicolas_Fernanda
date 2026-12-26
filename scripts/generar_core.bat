@echo off
rem Genera el RTL del core en build_hls. Uso: scripts\generar_core.bat (desde la raiz, con Vitis 2025.2 en el PATH)
cd /d "%~dp0.."
call vitis-run --mode hls --csim --config hls\hls_config.cfg --work_dir build_hls || exit /b 1
call v++ -c --mode hls --config hls\hls_config.cfg --work_dir build_hls || exit /b 1
