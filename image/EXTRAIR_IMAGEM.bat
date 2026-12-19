@echo off
setlocal
title Extrair GoodLuckOS A33 Panel 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0EXTRAIR_IMAGEM.ps1"
if errorlevel 1 (
  echo.
  echo A extracao ou a verificacao falhou. NAO grave a imagem no cartao.
  pause
  exit /b 1
)
echo.
pause
