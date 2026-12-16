@name("anyone can check health")
permit (
    principal,
    action == k8s::nonresource::Action::"get",
    resource is k8s::nonresource::NonResourceURL
) when {
    ["/healthz", "/livez", "/readyz"].contains(resource.path) ||
    resource.path like "/version*"
};
