permit (principal, action == Photos::Action::"viewPhoto", resource)
when { resource.sizeKb < "large" };
