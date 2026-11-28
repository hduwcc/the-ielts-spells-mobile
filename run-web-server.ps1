$flutterBin = "C:\Users\GOSU\Desktop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat"
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host " The IELTS Spells Mobile - Web Server Mode (Port 3002)" -ForegroundColor Green
Write-Host " Khong bi loi Socket / Tuong lua / Firewall tren Windows" -ForegroundColor Gray
Write-Host "========================================================" -ForegroundColor Cyan

Write-Host "Dang mo trinh duyet Chrome tai: http://localhost:3002..." -ForegroundColor Yellow
Start-Process "http://localhost:3002"
& $flutterBin run -d web-server --web-port=3002
