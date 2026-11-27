package galcredentials

import (
	"chain/runtime"
	"strings"
	"testing"
)

// NOTE: realm state persists across tests in this file, so each test mints
// a different agent address (agent1..agent31 below, the same addresses
// gno.land/p/nt/testutils/v0.TestAddress would derive: the name padded
// with "_" to 20 bytes, bech32-encoded with HRP "g"). TestRender runs
// first, while the registry is still empty.
func TestRender(t *testing.T) {
	res := Render("")
	want := "# GALcredentials\n\nAgent Passport / spending guard for AI agents on Gno.land.\n\nNo credentials yet.\n"
	if res != want {
		t.Fatalf("Render(\"\") = %q, want %q", res, want)
	}
}

func TestMintSetsOwnerAndLimits(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5x9047h6lta047h6lta047h6lyalhc5")
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	cred, ok := Get(agent)
	if !ok {
		t.Fatalf("Get(agent) = not found, want credential after Mint")
	}
	if cred.Agent != agent {
		t.Fatalf("Agent = %v, want %v", cred.Agent, agent)
	}
	if cred.Owner != owner {
		t.Fatalf("Owner = %v, want %v", cred.Owner, owner)
	}
	if cred.PerTxLimit != 100 {
		t.Fatalf("PerTxLimit = %v, want 100", cred.PerTxLimit)
	}
	if cred.DailyLimit != 1000 {
		t.Fatalf("DailyLimit = %v, want 1000", cred.DailyLimit)
	}
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0", cred.SpentToday)
	}
	if cred.Status != StatusActive {
		t.Fatalf("Status = %v, want active", cred.Status)
	}
	if cred.Runtime != "claude-test" {
		t.Fatalf("Runtime = %q, want %q", cred.Runtime, "claude-test")
	}
}

func TestDuplicateMintRejected(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xf047h6lta047h6lta047h6lvyra45")
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if rec := revive(func() { Mint(cross(cur), agent, 200, 2000, "claude-test") }); rec == nil {
		t.Fatalf("second Mint for same agent did not panic")
	}
	cred, ok := Get(agent)
	if !ok {
		t.Fatalf("Get(agent) = not found after rejected duplicate Mint")
	}
	if cred.PerTxLimit != 100 || cred.DailyLimit != 1000 {
		t.Fatalf("limits changed after rejected duplicate Mint: per-tx %v daily %v, want 100 1000", cred.PerTxLimit, cred.DailyLimit)
	}
}

func TestSetLimitsOwnerOnly(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	other := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	agent := address("g1v9nk2mn5xd047h6lta047h6lta047h6ln5smf5")
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	SetLimits(cross(cur), agent, 50, 500)
	cred, _ := Get(agent)
	if cred.PerTxLimit != 50 || cred.DailyLimit != 500 {
		t.Fatalf("limits after owner SetLimits: per-tx %v daily %v, want 50 500", cred.PerTxLimit, cred.DailyLimit)
	}
	testing.SetRealm(testing.NewUserRealm(other))
	if rec := revive(func() { SetLimits(cross(cur), agent, 999, 999) }); rec == nil {
		t.Fatalf("non-owner SetLimits did not panic")
	}
	cred, _ = Get(agent)
	if cred.PerTxLimit != 50 || cred.DailyLimit != 500 {
		t.Fatalf("limits changed after non-owner SetLimits: per-tx %v daily %v, want 50 500", cred.PerTxLimit, cred.DailyLimit)
	}
}

func TestRenderListsCredentials(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5x3047h6lta047h6lta047h6luljf05")
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	out := Render("")
	line := "- g1v9nk2mn5x3047h6lta047h6lta047h6luljf05: active, per-tx 100, daily 1000\n"
	if !strings.Contains(out, line) {
		t.Fatalf("Render(\"\") missing credential line %q in:\n%s", line, out)
	}
}

func TestRenderShowsOneCredential(t *testing.T) {
	agent := address("g1v9nk2mn5x3047h6lta047h6lta047h6luljf05")
	out := Render("/" + string(agent))
	want := "# GALcredentials\n\nAgent Passport / spending guard for AI agents on Gno.land.\n\n## Credential g1v9nk2mn5x3047h6lta047h6lta047h6luljf05\n\n- Owner: g1damkuetjta047h6lta047h6lta047h6lwwxf76\n- Status: active\n- Per-transaction limit: 100\n- Daily limit: 1000\n- Spent today: 0\n- Runtime: claude-test\n"
	if out != want {
		t.Fatalf("Render(\"/agent\") = %q, want %q", out, want)
	}
}

func TestRenderUnknownCredential(t *testing.T) {
	out := Render("/g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	want := "# GALcredentials\n\nAgent Passport / spending guard for AI agents on Gno.land.\n\nCredential not found.\n"
	if out != want {
		t.Fatalf("Render(\"/unknown\") = %q, want %q", out, want)
	}
}

func TestRenderColonPathShowsOneCredential(t *testing.T) {
	agent := address("g1v9nk2mn5x3047h6lta047h6lta047h6luljf05")
	out := Render(":" + string(agent))
	want := "# GALcredentials\n\nAgent Passport / spending guard for AI agents on Gno.land.\n\n## Credential g1v9nk2mn5x3047h6lta047h6lta047h6luljf05\n\n- Owner: g1damkuetjta047h6lta047h6lta047h6lwwxf76\n- Status: active\n- Per-transaction limit: 100\n- Daily limit: 1000\n- Spent today: 0\n- Runtime: claude-test\n"
	if out != want {
		t.Fatalf("Render(\":agent\") = %q, want %q", out, want)
	}
}

// --- Ticket 03: spending limits ---

// NOTE on time in tests: block time is fixed in `gno test`
// (time.Now().Unix() == 1234567890, day 14288). A "previous day" is
// therefore simulated in test setup by backdating the stored
// LastSpendDay; the reset decision itself is always exercised through
// the public AuthorizeSpend.
func TestIsActive(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5x4047h6lta047h6lta047h6lr0p0n5") // agent5
	unknown := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	if IsActive(agent) {
		t.Fatalf("IsActive(unminted agent) = true, want false")
	}
	if IsActive(unknown) {
		t.Fatalf("IsActive(unknown) = true, want false")
	}
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if !IsActive(agent) {
		t.Fatalf("IsActive(minted agent) = false, want true")
	}
}

func TestAuthorizeSpendAllowedAndCounted(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xe047h6lta047h6lta047h6ltka975") // agent6
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if got := AuthorizeSpend(cross(cur), agent, 60); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(agent, 60) = %q, want %q", got, SpendAllowed)
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 60 {
		t.Fatalf("SpentToday = %v, want 60", cred.SpentToday)
	}
	// Spending exactly the per-transaction limit is allowed.
	if got := AuthorizeSpend(cross(cur), agent, 100); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(agent, 100) = %q, want %q", got, SpendAllowed)
	}
	cred, _ = Get(agent)
	if cred.SpentToday != 160 {
		t.Fatalf("SpentToday = %v, want 160", cred.SpentToday)
	}
}

func TestAuthorizeSpendOverPerTxNeedsApproval(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xa047h6lta047h6lta047h6l5xwrz5") // agent7
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if got := AuthorizeSpend(cross(cur), agent, 150); got != SpendNeedsApproval {
		t.Fatalf("AuthorizeSpend(agent, 150) = %q, want %q", got, SpendNeedsApproval)
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (needs-approval spends count nothing)", cred.SpentToday)
	}
}

func TestAuthorizeSpendOverDailyDenied(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn58p047h6lta047h6lta047h6lf5phjg") // agent8
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 1000, 1000, "claude-test")
	if got := AuthorizeSpend(cross(cur), agent, 600); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(agent, 600) = %q, want %q", got, SpendAllowed)
	}
	// 600 + 500 = 1100 > daily 1000: denied, nothing counted.
	if got := AuthorizeSpend(cross(cur), agent, 500); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(agent, 500) = %q, want %q", got, SpendDenied)
	}
	// Over the per-transaction limit AND over the daily limit: denied
	// outright, never needs-approval.
	if got := AuthorizeSpend(cross(cur), agent, 1500); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(agent, 1500) = %q, want %q", got, SpendDenied)
	}
	// Non-positive amounts are denied and count nothing.
	if got := AuthorizeSpend(cross(cur), agent, 0); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(agent, 0) = %q, want %q", got, SpendDenied)
	}
	if got := AuthorizeSpend(cross(cur), agent, -50); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(agent, -50) = %q, want %q", got, SpendDenied)
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 600 {
		t.Fatalf("SpentToday = %v, want 600 (denied spends count nothing)", cred.SpentToday)
	}
}

func TestAuthorizeSpendDailyReset(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn589047h6lta047h6lta047h6lkyj3wg") // agent9
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if got := AuthorizeSpend(cross(cur), agent, 60); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(agent, 60) = %q, want %q", got, SpendAllowed)
	}
	// Simulate the next day: block time is fixed in `gno test`
	// (day 14288), so backdate the stored day to 14287 in test setup.
	// The reset decision itself runs through AuthorizeSpend below.
	credentials[agent].LastSpendDay = 14287
	if got := AuthorizeSpend(cross(cur), agent, 100); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(agent, 100) on new day = %q, want %q", got, SpendAllowed)
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 100 {
		t.Fatalf("SpentToday = %v, want 100 (yesterday's 60 reset, then 100 counted)", cred.SpentToday)
	}
	if cred.LastSpendDay != 14288 {
		t.Fatalf("LastSpendDay = %v, want 14288", cred.LastSpendDay)
	}
}

func TestIsActiveAgreesWithAuthorizeSpend(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	suspended := address("g1v9nk2mn5xyc47h6lta047h6lta047h6lartgh2") // agent11
	revoked := address("g1v9nk2mn5xye97h6lta047h6lta047h6lzsymcl")   // agent12
	unknown := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), suspended, 100, 1000, "claude-test")
	Mint(cross(cur), revoked, 100, 1000, "claude-test")
	// Suspend/Revoke are exercised through the real functions (ticket
	// 05); every check below goes through the public IsActive /
	// AuthorizeSpend.
	Suspend(cross(cur), suspended)
	Revoke(cross(cur), revoked)
	if IsActive(suspended) {
		t.Fatalf("IsActive(suspended) = true, want false")
	}
	if got := AuthorizeSpend(cross(cur), suspended, 10); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(suspended, 10) = %q, want %q", got, SpendDenied)
	}
	if IsActive(revoked) {
		t.Fatalf("IsActive(revoked) = true, want false")
	}
	if got := AuthorizeSpend(cross(cur), revoked, 10); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(revoked, 10) = %q, want %q", got, SpendDenied)
	}
	if IsActive(unknown) {
		t.Fatalf("IsActive(unknown) = true, want false")
	}
	if got := AuthorizeSpend(cross(cur), unknown, 10); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(unknown, 10) = %q, want %q", got, SpendDenied)
	}
	cred, _ := Get(suspended)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday(suspended) = %v, want 0", cred.SpentToday)
	}
}

// --- Ticket 04: approval gate ---

// NOTE on block height in tests: runtime.ChainHeight() is fixed in
// `gno test`, so an expired approval is simulated in test setup by
// backdating the stored ExpiresHeight below the current height; the
// expiry decision itself is always exercised through the public Approve.
func TestRequestApprovalCreatesPending(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xye47h6lta047h6lta047h6la60jzd") // agent13
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	// The request comes from the agent itself (any caller may request;
	// requesting creates no spending power, only the owner can approve).
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	if id != 1 {
		t.Fatalf("RequestApproval(agent, 150) = %v, want 1", id)
	}
	ap, ok := GetApproval(id)
	if !ok {
		t.Fatalf("GetApproval(1) = not found, want pending approval")
	}
	if ap.Agent != agent || ap.Amount != 150 || ap.Status != ApprovalPending {
		t.Fatalf("approval = %+v, want agent %v amount 150 status pending", ap, agent)
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (requesting counts nothing)", cred.SpentToday)
	}
	// AuthorizeSpend still agrees: the same spend needs approval.
	if got := AuthorizeSpend(cross(cur), agent, 150); got != SpendNeedsApproval {
		t.Fatalf("AuthorizeSpend(agent, 150) = %q, want %q", got, SpendNeedsApproval)
	}
}

func TestApproveAuthorizesOnce(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xy697h6lta047h6lta047h6lzjguwk") // agent14
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	testing.SetRealm(testing.NewUserRealm(owner))
	Approve(cross(cur), id)
	cred, _ := Get(agent)
	if cred.SpentToday != 150 {
		t.Fatalf("SpentToday = %v, want 150 after approve", cred.SpentToday)
	}
	ap, _ := GetApproval(id)
	if ap.Status != ApprovalApproved {
		t.Fatalf("approval status = %q, want approved", ap.Status)
	}
	// A second approve of the same ID must fail and count nothing more.
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("second Approve of the same ID did not panic")
	}
	cred, _ = Get(agent)
	if cred.SpentToday != 150 {
		t.Fatalf("SpentToday = %v, want 150 (second approve counted nothing)", cred.SpentToday)
	}
}

func TestRejectDenies(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xy647h6lta047h6lta047h6lacr45y") // agent15
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	testing.SetRealm(testing.NewUserRealm(owner))
	Reject(cross(cur), id)
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 after reject", cred.SpentToday)
	}
	ap, _ := GetApproval(id)
	if ap.Status != ApprovalRejected {
		t.Fatalf("approval status = %q, want rejected", ap.Status)
	}
	// Approving a rejected approval must fail.
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("Approve of a rejected approval did not panic")
	}
	cred, _ = Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (approve of rejected counted nothing)", cred.SpentToday)
	}
}

func TestExpiredApprovalUnusable(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xym97h6lta047h6lta047h6lztvxm3") // agent16
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	// Simulate expiry: block height is fixed in `gno test`, so backdate
	// the stored expiry below the current height in test setup. The
	// expiry decision itself runs through Approve below.
	approvals[id].ExpiresHeight = runtime.ChainHeight() - 1
	testing.SetRealm(testing.NewUserRealm(owner))
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("Approve of an expired approval did not panic")
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (expired approve counted nothing)", cred.SpentToday)
	}
	ap, _ := GetApproval(id)
	if ap.Status != ApprovalPending {
		t.Fatalf("approval status = %q, want pending (failed approve changes nothing)", ap.Status)
	}
}

func TestApprovalOwnerOnly(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	other := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	agent := address("g1v9nk2mn5xym47h6lta047h6lta047h6lap80pr") // agent17
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	testing.SetRealm(testing.NewUserRealm(other))
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("non-owner Approve did not panic")
	}
	if rec := revive(func() { Reject(cross(cur), id) }); rec == nil {
		t.Fatalf("non-owner Reject did not panic")
	}
	ap, _ := GetApproval(id)
	if ap.Status != ApprovalPending {
		t.Fatalf("approval status = %q, want pending (non-owner calls changed nothing)", ap.Status)
	}
	// The owner can still approve afterwards.
	testing.SetRealm(testing.NewUserRealm(owner))
	Approve(cross(cur), id)
	cred, _ := Get(agent)
	if cred.SpentToday != 150 {
		t.Fatalf("SpentToday = %v, want 150 after owner approve", cred.SpentToday)
	}
}

func TestRequestApprovalOverDailyCreatesNone(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xyu97h6lta047h6lta047h6lzksjty") // agent18
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	// Spend 900 of the daily 1000 first, through allowed spends.
	for i := 0; i < 9; i++ {
		if got := AuthorizeSpend(cross(cur), agent, 100); got != SpendAllowed {
			t.Fatalf("AuthorizeSpend(agent, 100) #%v = %q, want %q", i, got, SpendAllowed)
		}
	}
	// 900 + 150 = 1050 > daily 1000: denied outright, no approval.
	testing.SetRealm(testing.NewUserRealm(agent))
	if rec := revive(func() { RequestApproval(cross(cur), agent, 150) }); rec == nil {
		t.Fatalf("RequestApproval over the daily limit did not panic")
	}
	// A spend that fits the per-transaction limit needs no approval.
	if rec := revive(func() { RequestApproval(cross(cur), agent, 50) }); rec == nil {
		t.Fatalf("RequestApproval under the per-transaction limit did not panic")
	}
	// A failed request consumes no approval ID: create one valid
	// approval, note its ID, make the failing requests, then create
	// another valid approval and check its ID is exactly one higher.
	// (IDs are global across tests in this file, so only the difference
	// is asserted, never an absolute ID.)
	agent2 := address("g1v9nk2mn5xyu47h6lta047h6lta047h6laumm3k") // agent19
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent2, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent2))
	firstID := RequestApproval(cross(cur), agent2, 150)
	testing.SetRealm(testing.NewUserRealm(agent))
	if rec := revive(func() { RequestApproval(cross(cur), agent, 150) }); rec == nil {
		t.Fatalf("second RequestApproval over the daily limit did not panic")
	}
	testing.SetRealm(testing.NewUserRealm(agent2))
	if id := RequestApproval(cross(cur), agent2, 150); id != firstID+1 {
		t.Fatalf("RequestApproval(agent19, 150) again = %v, want %v (failed requests consumed no IDs)", id, firstID+1)
	}
}

func TestSuspendedCredentialApprovalCannotBeApproved(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xgc97h6lta047h6lta047h6l2sutqc") // agent20
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	// Suspend through the real function (ticket 05); the check below
	// goes through the public Approve.
	testing.SetRealm(testing.NewUserRealm(owner))
	Suspend(cross(cur), agent)
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("Approve for a suspended credential did not panic")
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (suspended approve counted nothing)", cred.SpentToday)
	}
}

// --- Ticket 05: kill switch ---

func TestSuspendDeniesSpends(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xgc47h6lta047h6lta047h6l46hz62") // agent21
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	Suspend(cross(cur), agent)
	cred, _ := Get(agent)
	if cred.Status != StatusSuspended {
		t.Fatalf("Status = %q, want suspended", cred.Status)
	}
	if IsActive(agent) {
		t.Fatalf("IsActive(suspended) = true, want false")
	}
	if got := AuthorizeSpend(cross(cur), agent, 10); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(suspended, 10) = %q, want %q", got, SpendDenied)
	}
	cred, _ = Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (suspended spend counted nothing)", cred.SpentToday)
	}
	// Suspending an already-suspended credential must fail.
	if rec := revive(func() { Suspend(cross(cur), agent) }); rec == nil {
		t.Fatalf("second Suspend did not panic")
	}
}

func TestReactivateAllowsSpendingAgain(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xge97h6lta047h6lta047h6l2fc34l") // agent22
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if got := AuthorizeSpend(cross(cur), agent, 60); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(agent, 60) = %q, want %q", got, SpendAllowed)
	}
	Suspend(cross(cur), agent)
	if got := AuthorizeSpend(cross(cur), agent, 10); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(suspended, 10) = %q, want %q", got, SpendDenied)
	}
	Reactivate(cross(cur), agent)
	cred, _ := Get(agent)
	if cred.Status != StatusActive {
		t.Fatalf("Status = %q, want active", cred.Status)
	}
	if !IsActive(agent) {
		t.Fatalf("IsActive(reactivated) = false, want true")
	}
	if got := AuthorizeSpend(cross(cur), agent, 60); got != SpendAllowed {
		t.Fatalf("AuthorizeSpend(reactivated, 60) = %q, want %q", got, SpendAllowed)
	}
	cred, _ = Get(agent)
	if cred.SpentToday != 120 {
		t.Fatalf("SpentToday = %v, want 120 (60 before suspend + 60 after reactivate)", cred.SpentToday)
	}
	// Reactivating an active credential must fail.
	if rec := revive(func() { Reactivate(cross(cur), agent) }); rec == nil {
		t.Fatalf("Reactivate of an active credential did not panic")
	}
	// Suspending an unknown credential must fail.
	unknown := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	if rec := revive(func() { Suspend(cross(cur), unknown) }); rec == nil {
		t.Fatalf("Suspend of an unknown credential did not panic")
	}
}

func TestRevokeIsTerminal(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xge47h6lta047h6lta047h6l4rnc0d") // agent23
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	Revoke(cross(cur), agent)
	cred, _ := Get(agent)
	if cred.Status != StatusRevoked {
		t.Fatalf("Status = %q, want revoked", cred.Status)
	}
	if IsActive(agent) {
		t.Fatalf("IsActive(revoked) = true, want false")
	}
	if got := AuthorizeSpend(cross(cur), agent, 10); got != SpendDenied {
		t.Fatalf("AuthorizeSpend(revoked, 10) = %q, want %q", got, SpendDenied)
	}
	// Revocation cannot be undone: reactivate and suspend both fail.
	if rec := revive(func() { Reactivate(cross(cur), agent) }); rec == nil {
		t.Fatalf("Reactivate after Revoke did not panic")
	}
	if rec := revive(func() { Suspend(cross(cur), agent) }); rec == nil {
		t.Fatalf("Suspend after Revoke did not panic")
	}
	// Revoking an already-revoked credential must fail.
	if rec := revive(func() { Revoke(cross(cur), agent) }); rec == nil {
		t.Fatalf("second Revoke did not panic")
	}
	// Revoking an unknown credential must fail.
	unknown := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	if rec := revive(func() { Revoke(cross(cur), unknown) }); rec == nil {
		t.Fatalf("Revoke of an unknown credential did not panic")
	}
	cred, _ = Get(agent)
	if cred.Status != StatusRevoked {
		t.Fatalf("Status = %q, want revoked (failed calls changed nothing)", cred.Status)
	}
}

func TestLifecycleOwnerOnly(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	other := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	agent := address("g1v9nk2mn5xg647h6lta047h6lta047h6l4plley") // agent25
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(other))
	if rec := revive(func() { Suspend(cross(cur), agent) }); rec == nil {
		t.Fatalf("non-owner Suspend did not panic")
	}
	if rec := revive(func() { Reactivate(cross(cur), agent) }); rec == nil {
		t.Fatalf("non-owner Reactivate did not panic")
	}
	if rec := revive(func() { Revoke(cross(cur), agent) }); rec == nil {
		t.Fatalf("non-owner Revoke did not panic")
	}
	cred, _ := Get(agent)
	if cred.Status != StatusActive {
		t.Fatalf("Status = %q, want active (non-owner calls changed nothing)", cred.Status)
	}
	// The owner can still suspend afterwards, and a non-owner still
	// cannot reactivate it.
	testing.SetRealm(testing.NewUserRealm(owner))
	Suspend(cross(cur), agent)
	testing.SetRealm(testing.NewUserRealm(other))
	if rec := revive(func() { Reactivate(cross(cur), agent) }); rec == nil {
		t.Fatalf("non-owner Reactivate of a suspended credential did not panic")
	}
	testing.SetRealm(testing.NewUserRealm(owner))
	Reactivate(cross(cur), agent)
	cred, _ = Get(agent)
	if cred.Status != StatusActive {
		t.Fatalf("Status = %q, want active after owner Reactivate", cred.Status)
	}
}

func TestApprovalCannotBeApprovedAfterSuspend(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xg697h6lta047h6lta047h6l2t5krk") // agent24
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	testing.SetRealm(testing.NewUserRealm(owner))
	Suspend(cross(cur), agent)
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("Approve for a suspended credential did not panic")
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (suspended approve counted nothing)", cred.SpentToday)
	}
	// Render shows the suspended status on the detail page.
	out := Render("/" + string(agent))
	if !strings.Contains(out, "- Status: suspended\n") {
		t.Fatalf("Render detail missing suspended status in:\n%s", out)
	}
}

func TestApprovalCannotBeApprovedAfterRevoke(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xgm97h6lta047h6lta047h6l2jsvk3") // agent26
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(agent))
	id := RequestApproval(cross(cur), agent, 150)
	testing.SetRealm(testing.NewUserRealm(owner))
	Revoke(cross(cur), agent)
	if rec := revive(func() { Approve(cross(cur), id) }); rec == nil {
		t.Fatalf("Approve for a revoked credential did not panic")
	}
	cred, _ := Get(agent)
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 (revoked approve counted nothing)", cred.SpentToday)
	}
	// Render shows the revoked status on the detail page and the list.
	out := Render("/" + string(agent))
	if !strings.Contains(out, "- Status: revoked\n") {
		t.Fatalf("Render detail missing revoked status in:\n%s", out)
	}
	list := Render("")
	line := "- g1v9nk2mn5xgm97h6lta047h6lta047h6l2jsvk3: revoked, per-tx 100, daily 1000\n"
	if !strings.Contains(list, line) {
		t.Fatalf("Render list missing revoked credential line %q in:\n%s", line, list)
	}
}

// --- Ticket 06: human proof ---

func TestAttachHumanProofStoresProof(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xgm47h6lta047h6lta047h6l4cm9vr") // agent27
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	AttachHumanProof(cross(cur), agent, "aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899", "c2lnbmF0dXJlLWJhc2U2NA==")
	cred, ok := Get(agent)
	if !ok {
		t.Fatalf("Get(agent) = not found after AttachHumanProof")
	}
	if cred.HumanProofHash != "aabbccddeeff00112233445566778899aabbccddeeff00112233445566778899" {
		t.Fatalf("HumanProofHash = %q, want the attached hash", cred.HumanProofHash)
	}
	if cred.HumanProofSig != "c2lnbmF0dXJlLWJhc2U2NA==" {
		t.Fatalf("HumanProofSig = %q, want the attached signature", cred.HumanProofSig)
	}
	// Attaching a proof changes nothing else about the credential.
	if cred.PerTxLimit != 100 || cred.DailyLimit != 1000 {
		t.Fatalf("limits changed after AttachHumanProof: per-tx %v daily %v, want 100 1000", cred.PerTxLimit, cred.DailyLimit)
	}
	if cred.SpentToday != 0 {
		t.Fatalf("SpentToday = %v, want 0 after AttachHumanProof", cred.SpentToday)
	}
	if cred.Status != StatusActive {
		t.Fatalf("Status = %q, want active after AttachHumanProof", cred.Status)
	}
	if cred.Owner != owner {
		t.Fatalf("Owner = %v, want %v after AttachHumanProof", cred.Owner, owner)
	}
}

func TestAttachHumanProofShownInRender(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xgu97h6lta047h6lta047h6l20vcxy") // agent28
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	AttachHumanProof(cross(cur), agent, "deadbeef00112233", "c2lnbmF0dXJlLWJhc2U2NA==")
	out := Render("/" + string(agent))
	if !strings.Contains(out, "- Human proof: deadbeef00112233\n") {
		t.Fatalf("Render detail missing human proof hash in:\n%s", out)
	}
	if !strings.Contains(out, "- Human proof signature: present\n") {
		t.Fatalf("Render detail missing signature presence in:\n%s", out)
	}
	// The signature itself is not printed in full on the page.
	if strings.Contains(out, "c2lnbmF0dXJlLWJhc2U2NA==") {
		t.Fatalf("Render detail prints the signature in full in:\n%s", out)
	}
}

func TestAttachHumanProofOwnerOnly(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	other := address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk")
	agent := address("g1v9nk2mn5xgu47h6lta047h6lta047h6l4983uk") // agent29
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	testing.SetRealm(testing.NewUserRealm(other))
	if rec := revive(func() { AttachHumanProof(cross(cur), agent, "aabbcc", "c2ln") }); rec == nil {
		t.Fatalf("non-owner AttachHumanProof did not panic")
	}
	cred, _ := Get(agent)
	if cred.HumanProofHash != "" || cred.HumanProofSig != "" {
		t.Fatalf("proof changed after non-owner AttachHumanProof: hash %q sig %q, want both empty", cred.HumanProofHash, cred.HumanProofSig)
	}
	if cred.PerTxLimit != 100 || cred.DailyLimit != 1000 || cred.SpentToday != 0 || cred.Status != StatusActive {
		t.Fatalf("credential changed after non-owner AttachHumanProof: %+v", cred)
	}
}

func TestAttachHumanProofReplaces(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xvc97h6lta047h6lta047h6l4q0duc") // agent30
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	AttachHumanProof(cross(cur), agent, "11111111", "c2lnMQ==")
	AttachHumanProof(cross(cur), agent, "22222222", "c2lnMg==")
	cred, _ := Get(agent)
	if cred.HumanProofHash != "22222222" || cred.HumanProofSig != "c2lnMg==" {
		t.Fatalf("proof after second attach = hash %q sig %q, want 22222222 / c2lnMg==", cred.HumanProofHash, cred.HumanProofSig)
	}
	// Replacing the proof changes nothing else.
	if cred.PerTxLimit != 100 || cred.DailyLimit != 1000 || cred.SpentToday != 0 || cred.Status != StatusActive {
		t.Fatalf("credential changed after replacing proof: %+v", cred)
	}
	out := Render("/" + string(agent))
	if !strings.Contains(out, "- Human proof: 22222222\n") {
		t.Fatalf("Render detail missing replaced proof hash in:\n%s", out)
	}
	if strings.Contains(out, "11111111") {
		t.Fatalf("Render detail still shows the old proof hash in:\n%s", out)
	}
}

func TestAttachHumanProofEmptyHashRejected(cur realm, t *testing.T) {
	owner := address("g1damkuetjta047h6lta047h6lta047h6lwwxf76")
	agent := address("g1v9nk2mn5xvc47h6lta047h6lta047h6l22yyx2") // agent31
	testing.SetRealm(testing.NewUserRealm(owner))
	Mint(cross(cur), agent, 100, 1000, "claude-test")
	if rec := revive(func() { AttachHumanProof(cross(cur), agent, "", "c2ln") }); rec == nil {
		t.Fatalf("AttachHumanProof with empty hash did not panic")
	}
	cred, _ := Get(agent)
	if cred.HumanProofHash != "" || cred.HumanProofSig != "" {
		t.Fatalf("proof stored after empty-hash attach: hash %q sig %q, want both empty", cred.HumanProofHash, cred.HumanProofSig)
	}
	// Unknown agent also panics.
	if rec := revive(func() {
		AttachHumanProof(cross(cur), address("g1da6xsetjta047h6lta047h6lta047h6ltrh8mk"), "aabbcc", "c2ln")
	}); rec == nil {
		t.Fatalf("AttachHumanProof for unknown agent did not panic")
	}
}
