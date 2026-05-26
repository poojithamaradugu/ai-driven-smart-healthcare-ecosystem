import subprocess
import time
import requests
import sys
import os

def check_endpoint(url):
    try:
        response = requests.get(url, timeout=2)
        return response.status_code == 200
    except requests.RequestException:
        return False

def run_system_test():
    print("=" * 60)
    print("STARTING E2E SYSTEM TESTING FOR SMART HOSPITAL SYSTEM")
    print("=" * 60)

    # 1. Start ML Microservice
    print("\n[1/5] Launching ML Microservice on Port 5000...")
    ml_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ml-service")
    ml_api_path = os.path.join(ml_dir, "api")
    ml_process = subprocess.Popen(
        [sys.executable, "ml_api.py"],
        cwd=ml_api_path,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True
    )

    # 2. Start Backend Spring Boot Service
    print("[2/5] Launching Spring Boot Backend on Port 8080...")
    backend_dir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "backend")
    # Use mvnw.cmd on Windows
    mvnw_cmd = os.path.join(backend_dir, "mvnw.cmd")
    backend_process = subprocess.Popen(
        [mvnw_cmd, "spring-boot:run"],
        cwd=backend_dir,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True
    )

    try:
        # 3. Wait for services to be ready
        print("\n[3/5] Waiting for both services to boot up (polling endpoints)...")
        ml_ready = False
        backend_ready = False
        
        # Max wait 30 seconds
        for i in range(30):
            time.sleep(2)
            if not ml_ready:
                ml_ready = check_endpoint("http://localhost:5000/health")
                if ml_ready:
                    print("  -> ML Microservice is ONLINE and healthy!")
            
            if not backend_ready:
                backend_ready = check_endpoint("http://localhost:8080/actuator/health")
                if backend_ready:
                    print("  -> Spring Boot Backend is ONLINE and healthy!")
                    
            if ml_ready and backend_ready:
                break
        
        if not (ml_ready and backend_ready):
            print("\n❌ Error: One or more services failed to boot in time.")
            sys.exit(1)

        # 4. Perform E2E User Journey Simulation
        print("\n[4/5] Running E2E User Journey Simulations...")
        
        # Scenario A: Register new patient
        print("  A. Registering new Patient...")
        register_payload = {
            "firstName": "John",
            "lastName": "Doe",
            "email": f"system_test_{int(time.time())}@example.com",
            "password": "securePassword123",
            "role": "PATIENT"
        }
        reg_response = requests.post(
            "http://localhost:8080/api/auth/register",
            json=register_payload
        )
        assert reg_response.status_code == 200, f"Registration failed: {reg_response.text}"
        reg_data = reg_response.json()
        token = reg_data["token"]
        print(f"     ✅ Patient registered successfully! Got JWT: {token[:20]}...")

        # Scenario B: Check ML Health via Backend REST API (Verifies Backend-to-ML connectivity)
        print("  B. Checking Backend-to-ML Bridge Connectivity...")
        headers = {"Authorization": f"Bearer {token}"}
        bridge_res = requests.get(
            "http://localhost:8080/api/ml/health",
            headers=headers
        )
        assert bridge_res.status_code == 200, f"Bridge check failed: {bridge_res.text}"
        print("     ✅ Backend to ML Service communication link is ACTIVE and running!")

        # Scenario C: Perform Disease Prediction Request
        print("  C. Submitting Symptoms for AI Diagnosis...")
        predict_payload = {
            "symptoms": ["fever", "cough"]
        }
        predict_res = requests.post(
            "http://localhost:8080/api/ml/predict",
            json=predict_payload,
            headers=headers
        )
        assert predict_res.status_code == 200, f"Prediction failed: {predict_res.text}"
        predict_data = predict_res.json()
        predictions = predict_data["predictions"]
        print("     ✅ AI Disease Prediction succeeded! Predictions returned:")
        for pred in predictions[:3]:
            print(f"       - Disease: {pred['name']} ({pred['probability']*100:.1f}% confidence)")

        print("\n" + "=" * 60)
        print("🎉 E2E SYSTEM TESTING COMPLETED SUCCESSFULLY WITH ZERO ERRORS!")
        print("=" * 60)

    except AssertionError as e:
        print(f"\n❌ System Test Failure: {str(e)}")
    except Exception as e:
        print(f"\n❌ Unexpected Failure: {str(e)}")
    finally:
        # 5. Clean teardown of subprocesses
        print("\n[5/5] Tearing down test environment...")
        ml_process.terminate()
        backend_process.terminate()
        
        # Kill command shells on Windows if running in background
        subprocess.run("taskkill /f /im java.exe", shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        subprocess.run("taskkill /f /im python.exe", shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print("🧹 Cleaned up all background services. System test ended.")

if __name__ == "__main__":
    run_system_test()
