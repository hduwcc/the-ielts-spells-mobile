$flutterBin = "C:\Users\GOSU\Desktop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat"
Write-Host "========================================================" -ForegroundColor Cyan
Write-Host " The IELTS Spells Mobile - Web Companion (Port 3002)" -ForegroundColor Green
Write-Host "========================================================" -ForegroundColor Cyan

# Don dep cache lock cu
Get-ChildItem -Path "$env:LOCALAPPDATA\Temp" -Filter "flutter_tools.*" -Directory -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "Dang mo trinh duyet Chrome tai http://localhost:3002..." -ForegroundColor Yellow
Start-Process "http://localhost:3002"

Write-Host "Dang khoi dong may chu Flutter Web (Port 3002)..." -ForegroundColor Yellow
& $flutterBin run -d web-server --web-port=3002
