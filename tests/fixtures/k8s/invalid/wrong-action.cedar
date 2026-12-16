// connect doesn't apply to configmaps
permit (principal, action == k8s::Action::"connect", resource is core::configmaps);
