# Cluster add-ons the Kubernetes manifests depend on:
#   - metrics-server: CPU/memory metrics for the HorizontalPodAutoscaler
#   - AWS Load Balancer Controller: turns the Ingress into an ALB
#   - EKS Pod Identity agent: gives the controller its IAM permissions

resource "aws_eks_addon" "pod_identity_agent" {
  cluster_name = aws_eks_cluster.devops_cluster.name
  addon_name   = "eks-pod-identity-agent"

  depends_on = [aws_eks_node_group.devops_nodes]
}

# ---------- AWS Load Balancer Controller ----------

resource "aws_iam_policy" "lb_controller" {
  name        = "AWSLoadBalancerControllerIAMPolicy"
  description = "Permissions for the AWS Load Balancer Controller (official policy from kubernetes-sigs/aws-load-balancer-controller)."
  policy      = file("${path.module}/policies/aws-load-balancer-controller.json")
}

resource "aws_iam_role" "lb_controller" {
  name = "eks-aws-load-balancer-controller"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lb_controller" {
  role       = aws_iam_role.lb_controller.name
  policy_arn = aws_iam_policy.lb_controller.arn
}

resource "aws_eks_pod_identity_association" "lb_controller" {
  cluster_name    = aws_eks_cluster.devops_cluster.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lb_controller.arn
}

resource "helm_release" "lb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.7.0"
  namespace  = "kube-system"

  values = [yamlencode({
    clusterName = aws_eks_cluster.devops_cluster.name
    region      = var.region
    vpcId       = aws_vpc.devops_vpc.id
    serviceAccount = {
      create = true
      name   = "aws-load-balancer-controller"
    }
  })]

  depends_on = [
    aws_eks_node_group.devops_nodes,
    aws_eks_addon.pod_identity_agent,
    aws_eks_pod_identity_association.lb_controller,
    aws_iam_role_policy_attachment.lb_controller,
  ]
}

# ---------- metrics-server ----------

resource "helm_release" "metrics_server" {
  name       = "metrics-server"
  repository = "https://kubernetes-sigs.github.io/metrics-server/"
  chart      = "metrics-server"
  version    = "3.14.0"
  namespace  = "kube-system"

  depends_on = [aws_eks_node_group.devops_nodes]
}
