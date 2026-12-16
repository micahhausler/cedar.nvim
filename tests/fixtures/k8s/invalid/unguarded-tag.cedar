// getTag needs a hasTag check
permit (principal is k8s::User, action == k8s::Action::"get", resource)
when { principal.extra.getTag("scopes").contains("read") };
