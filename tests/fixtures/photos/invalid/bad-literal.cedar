permit (principal, action == Photos::Action::"viewPhoto", resource)
when { context.ip.isInRange(ip("10.0.0.300")) };
