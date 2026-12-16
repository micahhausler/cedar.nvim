@id("share-with")
permit (principal == ?principal, action in Photos::Action::"read", resource in ?resource);

@id("team-share")
permit (
  principal is Photos::User in ?principal,
  action == Photos::Action::"viewPhoto",
  resource is Photos::Photo in ?resource
);
