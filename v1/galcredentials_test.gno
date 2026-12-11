package galcredentials

import (
	"strings"
	"testing"
)

// Realm state persists across tests; each test uses a fresh agent.
const testOwner = address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
const testOther = address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")

func TestRenderEmptyDashboard(t *testing.T) {
	out := Render("")
	if !strings.Contains(out, "GALcredentials v1") || !strings.Contains(out, "No credentials yet.") {
		t.Fatalf("empty dashboard unexpected:\n%s", out)
	}
}

func TestMintAndAllowedSpendAudited(cur realm, t *testing.T) {
	agent := address("g1v9nk2mn5x9047h6lta047h6lta047h6lyalhc5")
	testing.SetRealm(testing.NewUserRealm(testOwner))
	Mint(cross(cur), agent, 100, 1000, "agent-runtime")
	if d := AuthorizeSpend(cross(cur), agent, 40); d != SpendAllowed {
		t.Fatalf("decision = %v, want allowed", d)
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 40 || cred.TotalAuthorized != 40 {
		t.Fatalf("spent=%v total=%v, want 40/40", cred.SpentToday, cred.TotalAuthorized)
	}
	e, ok := GetAudit(AuditCount())
	if !ok || e.Decision != "allowed" || e.Amount != 40 || e.Agent != agent {
		t.Fatalf("last audit = %+v ok=%v", e, ok)
	}
}

func TestAllowlistEnforced(cur realm, t *testing.T) {
	agent := address("g1v9nk2mn5xf047h6lta047h6lta047h6lvyra45")
	good := address("g1v9nk2mn5x3047h6lta047h6lta047h6luljf05")
	bad := address("g1v9nk2mn5x4047h6lta047h6lta047h6lr0p0n5")
	testing.SetRealm(testing.NewUserRealm(testOwner))
	Mint(cross(cur), agent, 100, 1000, "rt")
	SetAllowlistOnly(cross(cur), agent, true)
	SetRecipientAllowed(cross(cur), agent, good, true)
	if d := AuthorizeSpendTo(cross(cur), agent, bad, "api", 10); d != SpendDenied {
		t.Fatalf("bad recipient decision = %v, want denied", d)
	}
	if d := AuthorizeSpendTo(cross(cur), agent, good, "api", 10); d != SpendAllowed {
		t.Fatalf("good recipient decision = %v, want allowed", d)
	}
	e, _ := GetAudit(AuditCount() - 1)
	if e.Decision != "denied" || e.Reason != "recipient not on allowlist" {
		t.Fatalf("denial audit = %+v", e)
	}
	// Non-owner cannot change the allowlist.
	testing.SetRealm(testing.NewUserRealm(testOther))
	if rec := revive(func() { SetRecipientAllowed(cross(cur), agent, bad, true) }); rec == nil {
		t.Fatalf("non-owner SetRecipientAllowed did not panic")
	}
}

func TestCategoryCapEnforced(cur realm, t *testing.T) {
	agent := address("g1v9nk2mn5xd047h6lta047h6lta047h6ln5smf5")
	recv := address("g1v9nk2mn5x3047h6lta047h6lta047h6luljf05")
	testing.SetRealm(testing.NewUserRealm(testOwner))
	Mint(cross(cur), agent, 100, 1000, "rt")
	SetCategoryLimit(cross(cur), agent, "api", 50)
	if d := AuthorizeSpendTo(cross(cur), agent, recv, "api", 40); d != SpendAllowed {
		t.Fatalf("first api spend = %v", d)
	}
	if d := AuthorizeSpendTo(cross(cur), agent, recv, "api", 20); d != SpendDenied {
		t.Fatalf("over-cap api spend = %v, want denied", d)
	}
	if d := AuthorizeSpendTo(cross(cur), agent, recv, "compute", 20); d != SpendAllowed {
		t.Fatalf("other category spend = %v, want allowed", d)
	}
	if got := CategorySpentToday(agent, "api"); got != 40 {
		t.Fatalf("CategorySpentToday(api) = %v, want 40", got)
	}
}

func TestExpiryAndRenew(cur realm, t *testing.T) {
	agent := address("g1v9nk2mn5xe047h6lta047h6lta047h6ltka975")
	testing.SetRealm(testing.NewUserRealm(testOwner))
	MintWithExpiry(cross(cur), agent, 100, 1000, "rt", 30)
	cred, _ := Get(agent)
	if cred.ExpiresAt <= cred.CreatedAt {
		t.Fatalf("ExpiresAt %v not after CreatedAt %v", cred.ExpiresAt, cred.CreatedAt)
	}
	if !IsActive(agent) {
		t.Fatalf("fresh expiring credential not active")
	}
	before := cred.ExpiresAt
	Renew(cross(cur), agent, 10)
	cred, _ = Get(agent)
	if cred.ExpiresAt != before+10*86400 {
		t.Fatalf("renewed expiry = %v, want %v", cred.ExpiresAt, before+10*86400)
	}
}

func TestApprovalFlowAudited(cur realm, t *testing.T) {
	agent := address("g1v9nk2mn5xa047h6lta047h6lta047h6l5xwrz5")
	recv := address("g1v9nk2mn5x3047h6lta047h6lta047h6luljf05")
	testing.SetRealm(testing.NewUserRealm(testOwner))
	Mint(cross(cur), agent, 100, 1000, "rt")
	if d := AuthorizeSpendTo(cross(cur), agent, recv, "api", 500); d != SpendNeedsApproval {
		t.Fatalf("over-limit decision = %v, want needs_approval", d)
	}
	id := RequestApprovalTo(cross(cur), agent, recv, "api", 500)
	Approve(cross(cur), id)
	cred, _ := Get(agent)
	if cred.SpentToday != 500 {
		t.Fatalf("SpentToday = %v, want 500 after approve", cred.SpentToday)
	}
	e, _ := GetAudit(AuditCount())
	if e.Decision != "approved" || e.Amount != 500 {
		t.Fatalf("approve audit = %+v", e)
	}
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("second Approve did not panic")
	}
}

func TestKillSwitchAndStats(cur realm, t *testing.T) {
	agent := address("g1v9nk2mn589047h6lta047h6lta047h6lkyj3wg")
	testing.SetRealm(testing.NewUserRealm(testOwner))
	Mint(cross(cur), agent, 100, 1000, "rt")
	Suspend(cross(cur), agent)
	if d := AuthorizeSpend(cross(cur), agent, 10); d != SpendDenied {
		t.Fatalf("suspended spend = %v, want denied", d)
	}
	Reactivate(cross(cur), agent)
	if d := AuthorizeSpend(cross(cur), agent, 10); d != SpendAllowed {
		t.Fatalf("reactivated spend = %v, want allowed", d)
	}
	Revoke(cross(cur), agent)
	if IsActive(agent) {
		t.Fatalf("revoked credential still active")
	}
	total, _, authorized, _, entries := Stats()
	if total < 1 || authorized < 10 || entries < 1 {
		t.Fatalf("stats total=%v authorized=%v entries=%v", total, authorized, entries)
	}
	out := Render("")
	if !strings.Contains(out, "Live stats") || !strings.Contains(out, "Recent audit entries") {
		t.Fatalf("dashboard missing sections:\n%s", out)
	}
	detail := Render("/" + string(agent))
	if !strings.Contains(detail, "Audit trail for this agent") {
		t.Fatalf("detail missing audit trail:\n%s", detail)
	}
}
