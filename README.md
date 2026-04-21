# 🚀 SHWAG — Kubernetes + Helm Deployment Guide
### Website Monitoring with Prometheus, Grafana & Blackbox Exporter

[![Frontend CI](https://github.com/Agammourya15/Website-Monitoring-with-Prometheus-Grafana-Blackbox-Exporter/actions/workflows/frontend-ci.yml/badge.svg)](https://github.com/Agammourya15/Website-Monitoring-with-Prometheus-Grafana-Blackbox-Exporter/actions/workflows/frontend-ci.yml)
[![Backend CI](https://github.com/Agammourya15/Website-Monitoring-with-Prometheus-Grafana-Blackbox-Exporter/actions/workflows/backend-ci.yml/badge.svg)](https://github.com/Agammourya15/Website-Monitoring-with-Prometheus-Grafana-Blackbox-Exporter/actions/workflows/backend-ci.yml)

---

## 📁 Project Structure Created

```
d:\SHWAG\
├── frontend/
│   ├── Dockerfile          ← NEW: Multi-stage build (Vite → Nginx)
│   └── nginx.conf          (already existed — routes /api to backend)
├── backend/
│   └── Dockerfile          ← NEW: Node.js/Express container
├── helm/
│   └── shwag/
│       ├── Chart.yaml
│       ├── values.yaml     ← All configuration lives here
│       └── templates/
│           ├── _helpers.tpl
│           ├── namespaces.yaml
│           ├── frontend.yaml     (Deployment + Service + HPA)
│           ├── backend.yaml      (Deployment + Service + HPA)
│           ├── mongodb.yaml      (StatefulSet + PVC + Service)
│           ├── ingress.yaml
│           ├── secrets.yaml
│           └── monitoring/
│               ├── prometheus.yaml    (RBAC + ConfigMap + Deployment + PVC + Service)
│               ├── blackbox.yaml      (ConfigMap + Deployment + Service)
│               ├── grafana.yaml       (ConfigMap + Deployment + PVC + Service)
│               └── alertmanager.yaml  (ConfigMap + Deployment + Service)
└── deploy.sh               ← One-command deploy script
```

---

## 🏗️ System Architecture

```
                       ┌──────────────────────────────────────────┐
                       │           Minikube Cluster               │
                       │                                          │
Browser ──► :30080 ──► │ [Frontend Nginx] ──► /api/ ──► [Backend] │
                       │       shwag ns            │    Node.js   │
                       │                           ▼              │
                       │                     [MongoDB SS]         │
                       │                                          │
Browser ──► :30090 ──► │ [Prometheus] ◄── scrape every 30s        │
Browser ──► :30300 ──► │ [Grafana]        monitoring ns           │
                       │                      │                   │
                       │              [Blackbox Exporter]         │
                       │              [Alertmanager]              │
                       └──────────────────────────────────────────┘

Data flow: Target Websites → Blackbox Exporter → Prometheus → Grafana
```

---

## ✅ Prerequisites — Install These First

### 1. Docker Desktop
- Download: https://www.docker.com/products/docker-desktop
- After install: `docker --version`

### 2. Minikube
```powershell
winget install Kubernetes.minikube
minikube version
```

### 3. kubectl
```powershell
winget install Kubernetes.kubectl
kubectl version --client
```

### 4. Helm
```powershell
winget install Helm.Helm
helm version
```

### 5. Git Bash (for running deploy.sh)
```powershell
winget install Git.Git
```

> **Quick check** — Run all at once:
> ```bash
> docker --version && minikube version && kubectl version --client && helm version
> ```

---

## 🔧 Step-by-Step Deployment

### STEP 1 — Start Minikube

```bash
minikube start --driver=docker --cpus=4 --memory=6144 --disk-size=30g
minikube status
```

Expected output:
```
type: Control Plane
host: Running
kubelet: Running
apiserver: Running
kubeconfig: Configured
```

---

### STEP 2 — Enable Required Addons

```bash
minikube addons enable ingress
minikube addons enable metrics-server
minikube addons enable storage-provisioner

# Verify
minikube addons list | grep -E "ingress|metrics-server|storage"
```

---

### STEP 3 — Point Docker to Minikube's Daemon

> This is critical — images built here go directly into Minikube without needing a registry.

```bash
# Git Bash / WSL
eval $(minikube docker-env)

# PowerShell
minikube -p minikube docker-env | Invoke-Expression
```

> ⚠️ Run ALL docker build commands in the **same terminal session** after this.

---

### STEP 4 — Build Docker Images

```bash
cd d:\SHWAG

docker build -t shwag-frontend:latest ./frontend
docker build -t shwag-backend:latest ./backend

# Verify
docker images | grep shwag
```

Expected:
```
shwag-frontend    latest    <id>   ...
shwag-backend     latest    <id>   ...
```

---

### STEP 5 — Configure Your Secrets

**Option A — Pass via CLI (recommended)**
```bash
helm upgrade --install shwag ./helm/shwag \
  --namespace shwag \
  --create-namespace \
  --set backend.env.MONGO_URI="mongodb://mongo:27017/shwag" \
  --set backend.env.JWT_SECRET="your-super-secret-jwt-key" \
  --set backend.env.EMAIL_USER="youremail@gmail.com" \
  --set backend.env.EMAIL_PASS="your-app-password" \
  --set backend.env.GOOGLE_CLIENT_ID="your-google-client-id"
```

**Option B — Override file** (create `d:\SHWAG\my-values.yaml`, do NOT commit to git):
```yaml
backend:
  env:
    MONGO_URI: "mongodb://mongo:27017/shwag"
    JWT_SECRET: "your-super-secret-jwt-key"
    EMAIL_USER: "youremail@gmail.com"
    EMAIL_PASS: "your-app-password"
    GOOGLE_CLIENT_ID: "your-google-client-id.apps.googleusercontent.com"
```

---

### STEP 6 — Deploy with Helm

```bash
cd d:\SHWAG

helm upgrade --install shwag ./helm/shwag \
  --namespace shwag \
  --create-namespace \
  --wait \
  --timeout 10m

# OR one-liner (Git Bash)
bash deploy.sh
```

Watch pods come up in another terminal:
```bash
kubectl get pods -n shwag -w
kubectl get pods -n monitoring -w
```

---

### STEP 7 — Verify All Pods Are Running

```bash
kubectl get all -n shwag
kubectl get all -n monitoring
```

Expected `shwag` namespace:
```
NAME                           READY   STATUS    RESTARTS   AGE
pod/shwag-frontend-xxx         1/1     Running   0          2m
pod/shwag-frontend-yyy         1/1     Running   0          2m
pod/shwag-backend-xxx          1/1     Running   0          2m
pod/shwag-backend-yyy          1/1     Running   0          2m
pod/mongo-0                    1/1     Running   0          2m

service/shwag-frontend   NodePort    ...   80:30080/TCP
service/shwag-backend    ClusterIP   ...   4000/TCP
service/mongo            ClusterIP   ...   27017/TCP
```

---

### STEP 8 — Get Access URLs

```bash
minikube ip
# e.g. 192.168.49.2

# Frontend:   http://192.168.49.2:30080
# Prometheus: http://192.168.49.2:30090
# Grafana:    http://192.168.49.2:30300
```

Or auto-open in browser:
```bash
minikube service shwag-frontend -n shwag
minikube service prometheus -n monitoring
minikube service grafana -n monitoring
```

---

### STEP 9 — Setup Ingress (Access via shwag.local)

```powershell
# Run PowerShell as Administrator
$ip = minikube ip
Add-Content -Path "C:\Windows\System32\drivers\etc\hosts" -Value "$ip  shwag.local"

# Now browse to:
# http://shwag.local/       → Frontend
# http://shwag.local/api/   → Backend API
```

---

### STEP 10 — Grafana Dashboard Setup

1. Open: `http://<minikube-ip>:30300`
2. Login: **admin** / **admin123**
3. Prometheus datasource → **auto-provisioned** ✅
4. Go to: **Dashboards → SHWAG Monitoring → Website Monitoring** ✅

**Import additional dashboards (by Grafana ID):**

| Dashboard | ID |
|-----------|----|
| Blackbox Exporter | `7587` |
| Kubernetes Cluster | `315` |
| Node Exporter Full | `1860` |
| MongoDB | `2583` |

Path: Dashboards → New → Import → Enter ID → Load

---

## 📊 Services Summary

| Service | URL | Notes |
|---------|-----|-------|
| SHWAG Frontend | `http://<ip>:30080` | React/Vite app via Nginx |
| SHWAG API | `http://<ip>:30080/api/` | Express REST API |
| Prometheus | `http://<ip>:30090` | Metrics + alert rules |
| Grafana | `http://<ip>:30300` | admin / admin123 |
| Alertmanager | ClusterIP only | Alert routing |
| Blackbox Exporter | ClusterIP only | HTTP probing |

---

## 🔔 Alert Rules Configured

| Alert | Trigger | Severity |
|-------|---------|----------|
| WebsiteDown | `probe_success == 0` for 1m | 🔴 Critical |
| SlowResponse | `probe_duration_seconds > 2s` for 5m | 🟡 Warning |
| SSLCertExpiringSoon | Expiry < 14 days | 🟡 Warning |
| HTTPError | Status >= 400 for 2m | 🟡 Warning |
| PodCrashLooping | Restarts > 3 in 5m | 🔴 Critical |
| HighCPUUsage | CPU > 80% for 5m | 🟡 Warning |

---

## 🐛 Debugging Commands

```bash
# Pod logs
kubectl logs -f deployment/shwag-backend -n shwag
kubectl logs -f deployment/grafana -n monitoring

# Describe pod (for ImagePullBackOff / pending errors)
kubectl describe pod <pod-name> -n shwag

# Check HPA
kubectl get hpa -n shwag

# Shell into pod
kubectl exec -it deployment/shwag-backend -n shwag -- /bin/sh

# Port-forward (alternative to NodePort)
kubectl port-forward svc/grafana 3000:3000 -n monitoring
kubectl port-forward svc/prometheus 9090:9090 -n monitoring

# Check Prometheus targets
# Open http://<ip>:30090/targets

# Reload Prometheus config
curl -X POST http://$(minikube ip):30090/-/reload
```

---

## 🔄 Common Operations

### Rebuild after code changes
```bash
eval $(minikube docker-env)
docker build -t shwag-frontend:latest ./frontend
kubectl rollout restart deployment/shwag-frontend -n shwag
```

### Scale a deployment
```bash
kubectl scale deployment shwag-backend -n shwag --replicas=4
```

### Add a website to monitor
```bash
helm upgrade shwag ./helm/shwag --namespace shwag --reuse-values \
  --set 'monitoring.blackbox.targets[0]=https://google.com' \
  --set 'monitoring.blackbox.targets[1]=https://yournewsite.com'
```

### Teardown
```bash
helm uninstall shwag --namespace shwag
kubectl delete namespace shwag monitoring
minikube stop
```

---

## ⚡ One-Command Scripts (Git Bash)

```bash
bash deploy.sh             # Full deploy
bash deploy.sh --rebuild   # Rebuild images + deploy
bash deploy.sh --no-monitoring   # App only, no Prometheus/Grafana
bash deploy.sh --teardown  # Clean everything
```

---

## 🎓 PromQL Reference

| What to measure | Query |
|-----------------|-------|
| Website UP/DOWN | `probe_success` |
| Response time | `probe_duration_seconds` |
| 24h uptime % | `avg_over_time(probe_success[24h]) * 100` |
| SSL days left | `(probe_ssl_earliest_cert_expiry - time()) / 86400` |
| HTTP status | `probe_http_status_code` |
| DNS lookup time | `probe_dns_lookup_time_seconds` |
| Pod restarts | `kube_pod_container_status_restarts_total` |
# Website-Monitoring-with-Prometheus-Grafana-Blackbox-Exporter
