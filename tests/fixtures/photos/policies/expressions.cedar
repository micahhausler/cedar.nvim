@id("network")
@advice("Sign in from the office\nor the \"VPN\"")
forbid (principal, action == Photos::Action::"viewPhoto", resource)
unless {
  context.ip.isInRange(ip("10.0.0.0/8")) || context.ip.isLoopback() || ip("fd00::/8").isIpv6()
};

@id("time")
permit (principal, action == Photos::Action::"viewPhoto", resource)
when {
  context.now < resource.taken.offset(duration("30d")) &&
  context.now.durationSince(principal.birthday).toDays() >= 18 * 365 &&
  context.session.age <= duration("1h30m") &&
  resource.taken > datetime("2020-01-01T00:00:00Z")
};

@id("mixed")
permit (
  principal in Photos::Team::"family",
  action == Photos::Action::"viewPhoto",
  resource in Photos::Album::"trips"
)
when {
  if context.session has mfa then context.session.mfa else principal.role == Photos::Role::"editor"
}
when { principal.trust.greaterThanOrEqual(decimal("0.75")) }
when { resource.sizeKb - 10 < 5000 && !(resource.sizeKb == -1) }
when { resource.labels.containsAny(["beach", "snow"]) && !resource.labels.isEmpty() }
when { resource.hasTag("camera") && resource.getTag("camera") like "*\*pro*" }
unless { principal has home && principal.home has "postal code" && principal.home["postal code"] == "00000" };

@id("delete")
permit (principal, action == Photos::Action::"delete photo", resource)
when { resource.owner == principal && context.confirmed };
