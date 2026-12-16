// -----------------------------------------------------------------------------
// Label-based ownership: anyone in dev reads configmaps, owners change them.
// -----------------------------------------------------------------------------

@name("dev can read configmaps")
permit (
    principal is k8s::User,
    action in [
        k8s::Action::"get",
        k8s::Action::"list",
        k8s::Action::"watch"
    ],
    resource is core::configmaps
) when {
    principal.groups.contains("dev")
};

@name("users create configmaps they own")
permit (
    principal is k8s::User,
    action == k8s::Action::"create",
    resource is core::configmaps
) when {
    resource has request.metadata.labels &&
    resource.request.metadata.labels.hasTag("owner") &&
    resource.request.metadata.labels.getTag("owner") == principal.username
};

// checks both objects, so an update can't hand ownership to someone else
@name("owners update configmaps")
permit (
    principal is k8s::User,
    action in [k8s::Action::"update", k8s::Action::"patch"],
    resource is core::configmaps
) when {
    resource has stored.metadata.labels &&
    resource.stored.metadata.labels.hasTag("owner") &&
    resource.stored.metadata.labels.getTag("owner") == principal.username &&
    resource has request.metadata.labels &&
    resource.request.metadata.labels.hasTag("owner") &&
    resource.request.metadata.labels.getTag("owner") == principal.username
};
