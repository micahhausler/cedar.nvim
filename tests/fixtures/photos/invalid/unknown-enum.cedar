permit (principal, action == Photos::Action::"viewPhoto", resource)
when { principal.role == Photos::Role::"owner" };
