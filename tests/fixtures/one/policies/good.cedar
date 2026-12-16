// owners can view
@id("owner-view")
permit (
  principal is App::User in App::Group::"staff",
  action == App::Action::"view",
  resource
)
when { principal == resource.owner && context.ip.isInRange(ip("10.0.0.0/8")) }
unless { {action: 1, b: "x\n"}.action > 2 };
