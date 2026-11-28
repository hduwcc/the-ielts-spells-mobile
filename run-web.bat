@echo off
echo ========================================================
echo  The IELTS Spells Mobile - Web Companion (Port 3002)
echo ========================================================
echo Dang don dep cac tien trinh cu va cache tam...
taskkill /F /IM dart.exe 2>nul
rmdir /s /q "%LOCALAPPDATA%\Temp\flutter_tools*" 2>nul

echo Dang mo trinh duyet Chrome tai http://localhost:3002...
start http://localhost:3002

echo Dang khoi dong may chu Flutter Web (Port 3002)...
"C:\Users\GOSU\Desktop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat" run -d web-server --web-port=3002
