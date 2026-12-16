@name("only basic-auth secrets")
forbid (
    principal,
    action in [k8s::Action::"create", k8s::Action::"update"],
    resource is core::secrets
) unless {
    resource has request.v1.type &&
    resource.request.v1.type == "kubernetes.io/basic-auth"
};

@name("no host networking outside kube-system")
forbid (principal, action == k8s::Action::"create", resource is core::pods)
when {
    resource has request.v1.spec.hostNetwork &&
    resource.request.v1.spec.hostNetwork
}
unless { resource.namespace.name == "kube-system" };

@name("no exec into system pods")
forbid (
    principal,
    action == k8s::Action::"connect",
    resource is core::pods_exec
) when {
    resource.namespace.name like "kube-*"
} unless {
    principal is k8s::ServiceAccount && principal.namespace == resource.namespace
};

// forbid (
//     principal,
//     action,
//     resource
// );
