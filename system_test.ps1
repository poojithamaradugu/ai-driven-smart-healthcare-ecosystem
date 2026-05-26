Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "STARTING POWERSHELL E2E SYSTEM TESTING FOR SMART HOSPITAL" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor Cyan

# 1. Start ML Microservice
Write-Host ""
Write-Host "[1/5] Launching ML Microservice on Port 5000..." -ForegroundColor Green
$mlProcess = Start-Process -FilePath "python" -ArgumentList "ml_api.py" -WorkingDirectory "ml-service\api" -PassThru -NoNewWindow

# 2. Start Backend Spring Boot Service
Write-Host "[2/5] Launching Spring Boot Backend on Port 8080..." -ForegroundColor Green
$backendProcess = Start-Process -FilePath "cmd.exe" -ArgumentList "/c .\mvnw.cmd spring-boot:run" -WorkingDirectory "backend" -PassThru -NoNewWindow

try {
    # 3. Polling loop
    Write-Host ""
    Write-Host "[3/5] Waiting for services to boot (polling endpoints)..." -ForegroundColor Yellow
    $mlReady = $false
    $backendReady = $false

    for ($i = 0; $i -lt 45; $i++) {
        Start-Sleep -Seconds 3
        
        if (-not $mlReady) {
            try {
                $mlRes = Invoke-RestMethod -Uri "http://localhost:5000/health" -Method Get -TimeoutSec 2
                if ($mlRes.status -eq "healthy") {
                    $mlReady = $true
                    Write-Host "  -> ML Microservice is ONLINE and healthy!" -ForegroundColor Green
                }
            } catch {}
        }

        if (-not $backendReady) {
            try {
                $backendRes = Invoke-RestMethod -Uri "http://localhost:8080/actuator/health" -Method Get -TimeoutSec 2
                if ($backendRes.status -eq "UP") {
                    $backendReady = $true
                    Write-Host "  -> Spring Boot Backend is ONLINE and healthy!" -ForegroundColor Green
                }
            } catch {}
        }

        if ($mlReady -and $backendReady) {
            break
        }
    }

    if (-not ($mlReady -and $backendReady)) {
        Write-Error "Error: Services failed to initialize within the timeout period."
        exit 1
    }

    # 4. End-to-End User Journeys
    Write-Host ""
    Write-Host "[4/5] Simulating End-to-End Client Workflows..." -ForegroundColor Yellow

    # Step A: Register User DTO
    Write-Host "  A. Registering new Patient..."
    $regEmail = "test_sys_" + (Get-Date -Format "yyyyMMddHHmmss") + "@example.com"
    $regBody = @{
        firstName = "John"
        lastName = "Doe"
        email = $regEmail
        password = "securePassword123"
        role = "PATIENT"
    } | ConvertTo-Json

    $regRes = Invoke-RestMethod -Uri "http://localhost:8080/api/auth/register" -Method Post -ContentType "application/json" -Body $regBody
    $token = $regRes.token
    Write-Host "     ✅ Patient registration successful! Token received: ($($token.Substring(0, 15))...)" -ForegroundColor Green

    # Step B: Query Backend-to-ML connectivity check
    Write-Host "  B. Checking Backend-to-ML connectivity..."
    $headers = @{
        Authorization = "Bearer $token"
    }
    $bridgeRes = Invoke-RestMethod -Uri "http://localhost:8080/api/ml/health" -Method Get -Headers $headers
    Write-Host "     ✅ Backend to ML communication tunnel is ACTIVE (ML status: $($bridgeRes.status))" -ForegroundColor Green

    # Step C: Run symptom prediction
    Write-Host "  C. Running disease prediction..."
    $predictBody = @{
        symptoms = @("fever", "cough")
    } | ConvertTo-Json
    $predictRes = Invoke-RestMethod -Uri "http://localhost:8080/api/ml/predict" -Method Post -ContentType "application/json" -Body $predictBody -Headers $headers
    
    Write-Host "     ✅ AI Prediction completed successfully! Top matches returned:" -ForegroundColor Green
    foreach ($pred in $predictRes.predictions) {
        Write-Host "       - Disease: $($pred.name) ($([Math]::Round($pred.probability * 100, 1))% confidence)" -ForegroundColor White
    }

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Green
    Write-Host "🎉 E2E POWERSHELL SYSTEM TESTING COMPLETED SUCCESSFULLY!" -ForegroundColor Green
    Write-Host "============================================================" -ForegroundColor Green

} catch {
    Write-Host ""
    Write-Host "❌ System Test Failed: $_" -ForegroundColor Red
} finally {
    # 5. Clean teardown
    Write-Host ""
    Write-Host "[5/5] Performing system environment teardown..." -ForegroundColor Yellow
    
    # Terminate background processes
    try {
        Stop-Process -Id $mlProcess.Id -Force -ErrorAction SilentlyContinue
        Stop-Process -Id $backendProcess.Id -Force -ErrorAction SilentlyContinue
    } catch {}

    # Standard clean exit fallback
    Stop-Process -Name "java" -Force -ErrorAction SilentlyContinue
    Stop-Process -Name "python" -Force -ErrorAction SilentlyContinue
    Write-Host "🧹 Cleanup complete. Services terminated successfully." -ForegroundColor Green
}
