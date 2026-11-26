@echo off
chcp 65001 >nul
title IM@S Live 特效字幕启动器 (VSFilterMod 隔离模式)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0live_launcher.ps1" %*
if errorlevel 1 (
    echo.
    echo [提示] 启动过程中发生异常，请查看上方提示信息。
    pause
)
