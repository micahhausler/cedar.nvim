// request is optional and needs a has check
permit (principal is k8s::User, action == k8s::Action::"create", resource is core::secrets)
when { resource.request.kind == "Secret" };
