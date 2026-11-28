@echo off
echo ========================================================
echo  The IELTS Spells Mobile - Web Server Mode (Port 3002)
echo  Khong bi loi Socket / Tuong lua / Firewall tren Windows
echo ========================================================
echo Dang mo trinh duyet Chrome tai: http://localhost:3002...
start http://localhost:3002
"C:\Users\GOSU\Desktop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat" run -d web-server --web-port=3002
