#!/bin/bash
# one time setup of the local cluster + monitoring + logging
set -e

minikube start --cpus=4 --memory=6g --cni=calico
minikube addons enable metrics-server

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo add grafana https://grafana.github.io/helm-charts
helm repo update

helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace -f monitoring/prometheus-values.yaml
helm upgrade --install loki grafana/loki-stack \
  -n logging --create-namespace -f logging/loki-values.yaml

kubectl apply -f k8s/00-namespace.yaml
kubectl -n bookshelf create secret generic bookshelf-db \
  --from-literal=DB_USER=bookshelf \
  --from-literal=DB_PASSWORD="$(openssl rand -hex 12)" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f k8s/
kubectl apply -f monitoring/k8s-servicemonitor.yaml -f monitoring/k8s-alert-rules.yaml

# grafana in kube-prometheus-stack loads any configmap with label grafana_dashboard=1
kubectl -n monitoring create configmap bookshelf-dashboard \
  --from-file=monitoring/grafana/bookshelf-dashboard.json \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n monitoring label configmap bookshelf-dashboard grafana_dashboard=1 --overwrite

echo
echo "app      : http://$(minikube ip):30080"
echo "preview  : http://$(minikube ip):30081"
echo "grafana  : http://$(minikube ip):32000  (admin / admin123)"
echo "prometheus: http://$(minikube ip):32090"
