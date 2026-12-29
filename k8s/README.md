# Kubernetes (minikube)

## Deploy
    minikube start && minikube addons enable metrics-server
    docker build --build-arg APP_VERSION=0.1.0 -t devops-task:0.1.0 .
    minikube image load devops-task:0.1.0
    cp k8s/secret.env.example k8s/secret.env   # set a real value
    kubectl apply -k k8s
    kubectl -n devops-task port-forward svc/app 8081:80

Ingress: `minikube addons enable ingress`, then send `Host: devops-task.local`.
Port-forward is the documented alternative.

## Secrets
`secret.env` is git-ignored; only the example is committed. `API_KEY` is a placeholder,
the app does not use it yet. A Kubernetes Secret is base64-encoded, not encrypted.

## Changes for production on EKS
- Ingress: AWS Load Balancer Controller with TLS from ACM (community ingress-nginx is retired).
- Secrets: AWS Secrets Manager through External Secrets Operator, with KMS encryption.
- AWS permissions: IAM roles for service accounts, no static keys.
- Scaling: Karpenter or Cluster Autoscaler for nodes, alongside the HPA.
- Availability: nodes in several zones, topology spread and a PodDisruptionBudget.
- Images: pulled from ECR by immutable commit SHA tag.
