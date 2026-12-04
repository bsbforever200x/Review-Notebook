@echo off
chcp 65001 >nul
cd /d "%~dp0"
echo 正在启动错题本（Review Notebook）...
echo 首次使用请先执行: npm install
echo.
npm run dev
pause
