"""v0.4 balance simulation (python tools/balance_v04.py, optionally with overrides such as
'["pads"]["apartment"]=6000'): mirrors the formulas in Jobs/JobKinds, Jobs/Progression, Jobs/Skim,
Jobs/Retaliation, Jobs/Crew and the numbers in shared/Config (copied below; keep in step)."""
import sys

CFG = dict(
    tiers={  # name: (payout lo, hi, units lo, hi, minRep, typical route seconds by car)
        "Routine": (700, 1300, 4, 6, 0, 48),
        "Standard": (1300, 2300, 6, 9, 8, 80),
        "High-value": (3600, 5850, 8, 12, 25, 130),
    },
    rep_gain={"Routine": 3, "Standard": 5, "High-value": 8},  # Reputation.Gain (syndicate rep)
    street_gain={"Routine": 3, "Standard": 5, "High-value": 8},  # Progression.Gain
    ranks=[("courier", 0), ("runner", 15), ("hauler", 150), ("captain", 400), ("kingpin", 900)],
    kinds={  # id: rank, tiers allowed, PayScale, UnitScale, RepScale, time factor (route time multiplier)
        "backpack": ("courier", ["Routine"], 0.55, 0.5, 1.0, 1.0),
        "car": ("runner", None, 1.0, 1.0, 1.0, 1.0),
        "van": ("hauler", ["Standard", "High-value"], 1.7, 1.8, 1.6, 1.15),
        "boat": ("captain", None, 6.8, 2.5, 2.2, 1.1),
        "plane": ("kingpin", None, 9.6, 3.0, 3.0, 0.8),
    },
    generosity=[0.85, 1.15, 1.4],
    vengefulness={"saltline": 0.2, "marlow": 0.9, "ridgeback": 0.5},
    police_priority={"saltline": 0.85, "marlow": 1.0, "ridgeback": 1.3},
    tier_risk={"Routine": 0.8, "Standard": 1.0, "High-value": 1.5},
    unit_value={"Routine": 115, "Standard": 140, "High-value": 185},
    fence_cut=0.3, hot_scale=0.55,
    skim=dict(base=0.08, per_fraction=0.9, trust_relief=0.45, max_chance=0.95, grudge=10, grudge_per=60),
    rep_fail=6, rep_skimmed_scale=2,
    retaliation=dict(levels=[10, 35, 70, 110, 160], fine_mult=3, fine_min=300, bounty_mult=6, bounty_min=1500, rob=0.4,
                     half_life_h=3),
    pads={"motel": 1500, "apartment": 7500},
    raid_per_k=0.03, raid_max=0.6,
    fixer_cut=0.15, broker_cooldown_s=300,
    lt_bonus=0.2, lt_rival=0.5,
    # seconds per job that aren't the route: getting to the pickup (about the route again for
    # road jobs), the code word, loading and the handover
    overhead_s=40,
    # cargo rules (Config.Runs.Traits): pay scale, cut per crash or second, floor, driven kinds
    # only, needs cash on delivery; and the share of each tier's four cargoes that has each
    traits={"fragile": (1.15, 0.1, 0.5, True, True), "hot": (1.25, 0, 1, False, False),
            "timed": (1.2, 0.01, 0.6, False, True), "heavy": (1.15, 0, 1, True, False)},
    cargo={"Routine": {"timed": 1}, "Standard": {"fragile": 1, "heavy": 1, "hot": 1}, "High-value": {"fragile": 2, "hot": 1, "timed": 1}},
    cash_terms=8 / 12,  # the share of jobs paid in cash on delivery (Payments.TermWeights)
    bonus_share=0.1,
    # how players run them: chance of each bonus, crashes a run, seconds late when late
    # the hot streak (Config.Runs.Streak): from which delivery, first share, step, most
    streak=(2, 0.1, 0.05, 0.3),
    # and how players run it: chance of losing the pot on each job, jobs before they collect
    streak_players={"careless": (0.2, 4), "typical": (0.08, 5), "perfect": (0, 10)},
    # surprises (Config.Runs.Surprises) on road jobs: chance of one, and what each adds to the pay
    surprises=dict(chance=0.2, reroute=0.2, chase=0.15, offer=1.6),
    # and how players take them: chance of keeping the cargo in a chase, and of selling to a buyer
    surprise_players={"careless": (0.6, 0.5), "typical": (0.85, 0.3), "perfect": (1, 0.3)},
    # jobs with a friend (Config.Partners): the partner's share of the pay (never of a job more than
    # one size above their rank) and of the Street Rep, the host's extra, and paid jobs an hour
    partners=dict(pay=0.6, rep=0.5, host=0.1, per_hour=20, surprise=0.35, chase_share=0.6, team_step=0.05, team_max=0.15,
                  crew_scale=[1, 0.85, 0.7], host_extra=0.05),
    # average tier pay before the loop rework, to compare with (v0.7)
    old_pay={"Routine": 575, "Standard": 1050, "High-value": 1850},
    players={"careless": (0.3, 0.2, 0.4, 2.0, 30), "typical": (0.5, 0.45, 0.65, 0.9, 20), "perfect": (1, 1, 1, 0, 0)},
)

for arg in sys.argv[1:]:
    k, v = arg.split("=")
    exec(f"CFG{k} = {v}")


def payout(tier, kind):
    lo, hi = CFG["tiers"][tier][0:2]
    base = (lo + hi) / 2 * sum(CFG["generosity"]) / 3
    scale = CFG["kinds"][kind][2]
    return max(50, round(base * scale / 50) * 50)


def units(tier, kind):
    lo, hi = CFG["tiers"][tier][2:4]
    return max(1, round((lo + hi) / 2 * CFG["kinds"][kind][3]))


def minutes(tier, kind):
    route = CFG["tiers"][tier][5] * CFG["kinds"][kind][5]
    # to the pickup and on to the dropoff, plus the handoffs
    return (2 * route + CFG["overhead_s"]) / 60


def street(tier, kind):
    return max(1, round(CFG["street_gain"][tier] * CFG["kinds"][kind][4]))


def tiers_for(kind):
    allowed = CFG["kinds"][kind][1]
    return [t for t in CFG["tiers"] if allowed is None or t in allowed]


def rank_index(rank):
    return [r for r, _ in CFG["ranks"]].index(rank)


print("== Jobs by size and tier ==")
print(f"{'kind':9}{'tier':12}{'pay':>7}{'units':>6}{'min':>6}{'$/min':>8}{'SR':>4}{'SR/min':>8}")
for kind in CFG["kinds"]:
    for tier in tiers_for(kind):
        p, m = payout(tier, kind), minutes(tier, kind)
        print(f"{kind:9}{tier:12}{p:7d}{units(tier, kind):6d}{m:6.1f}{p / m:8.0f}{street(tier, kind):4d}{street(tier, kind) / m:8.2f}")

print("\n== Rank pacing (best job the rank and syndicate reputation allow, one syndicate) ==")
sr, syn_rep, t, cash = 0, 0, 0.0, 0
rank = "courier"
jobs = 0
milestones = []
while rank != "kingpin" and jobs < 2000:
    best = None
    for kind, spec in CFG["kinds"].items():
        if rank_index(spec[0]) > rank_index(rank):
            continue
        for tier in tiers_for(kind):
            if syn_rep < CFG["tiers"][tier][4]:
                continue
            rate = street(tier, kind) / minutes(tier, kind)
            if not best or rate > best[0]:
                best = (rate, kind, tier)
    _, kind, tier = best
    sr += street(tier, kind)
    syn_rep = min(100, syn_rep + CFG["rep_gain"][tier])
    t += minutes(tier, kind)
    cash += payout(tier, kind)
    jobs += 1
    for r, need in CFG["ranks"]:
        if sr >= need and rank_index(r) > rank_index(rank):
            rank = r
            milestones.append((r, jobs, t, cash, kind, tier))
for r, j, tt, c, kind, tier in milestones:
    print(f"{r:9} after {j:4d} jobs, {tt / 60:5.1f} h played, ${c:>9,} earned (last job: {kind} {tier})")

print("\n== Skimming (first skim, reputation 20; the cost if caught) ==")
S = CFG["skim"]
print(f"{'synd':10}{'kept':>5}{'of':>4}{'notice':>8}{'gain':>7}{'pay lost':>9}{'rep lost':>9}{'grudge':>8}{'  first catch leads to'}")
for syn, v in CFG["vengefulness"].items():
    for tier in ["Routine", "High-value"]:
        n = units(tier, "car")
        for kept in [1, n // 3, n - 1]:
            share = kept / n
            p = min(S["max_chance"], (S["base"] + S["per_fraction"] * share) * (0.5 + v) * (1 - S["trust_relief"] * 20 / 100))
            hot = CFG["tier_risk"][tier] * CFG["police_priority"][syn] >= 1
            gain = kept * round(CFG["unit_value"][tier] * (1 - CFG["fence_cut"]) * (CFG["hot_scale"] if hot else 1))
            lost = payout(tier, "car") * share
            rep = CFG["rep_fail"] * CFG["rep_skimmed_scale"] * (0.5 + v)
            score = (S["grudge"] + S["grudge_per"] * share) * (0.5 + v)
            lv = sum(1 for L in CFG["retaliation"]["levels"] if score >= L)
            what = ["nothing", "a warning", "a fine", "a hit squad", "a bounty", "a ban"][lv]
            ev = gain - p * lost
            print(f"{syn:10}{kept:5d}{n:4d}{p:8.0%}{gain:7d}{lost:9.0f}{rep:9.1f}{score:8.1f}  {what}; EV ${ev:+.0f} and {p * rep:.1f} rep")

print("\n== Repeat skimming from one syndicate (rep 20, one unit of a Standard car job, every job, half-life ignored) ==")
for syn, v in CFG["vengefulness"].items():
    score, cash_gain, caught, n = 0.0, 0, 0, units("Standard", "car")
    for i in range(10):
        p = min(S["max_chance"], (S["base"] + S["per_fraction"] / n) * (0.5 + v) * (1 + 0.35 * i) * (1 - S["trust_relief"] * 0.2))
        cash_gain += round(CFG["unit_value"]["Standard"] * 0.7) - p * payout("Standard", "car") / n
        score += p * (S["grudge"] + S["grudge_per"] / n) * (0.5 + v)
        caught += p
    lv = sum(1 for L in CFG["retaliation"]["levels"] if score >= L)
    print(f"{syn:10} ten skims: +${cash_gain:,.0f} expected, caught {caught:.1f} times, grudge {score:.0f} -> " +
          ["nothing", "warning", "fine", "hit squad", "bounty", "ban"][lv])

print("\n== Crash pads against income (an hour of the rank's best jobs) ==")
for r in ["courier", "runner", "hauler", "captain"]:
    best = max(((payout(t, k) / minutes(t, k), k, t) for k, s in CFG["kinds"].items() if rank_index(s[0]) <= rank_index(r) for t in tiers_for(k)))
    hourly = best[0] * 60
    print(f"{r:9} ~${hourly:8,.0f}/h ({best[1]} {best[2]}): motel a day = {CFG['pads']['motel'] / hourly * 60:4.1f} min of work, apartment = {CFG['pads']['apartment'] / hourly * 60:4.1f} min")
for place, rent in CFG["pads"].items():
    print(f"{place:9} paid in cash once: raid chance {min(CFG['raid_max'], rent / 1000 * CFG['raid_per_k']):.0%} per arrest; a week of cash rent: {min(CFG['raid_max'], 7 * rent / 1000 * CFG['raid_per_k']):.0%}")

print("\n== Fixer and lieutenant ==")
for kind in CFG["kinds"]:
    best = max(payout(t, kind) for t in tiers_for(kind))
    cut = best * CFG["fixer_cut"]
    print(f"broker a {kind:8} job: ${cut:6,.0f}  -> ${cut * 3600 / CFG['broker_cooldown_s']:7,.0f}/h at most, passively")
for kind in ["car", "boat"]:
    p, m = payout("High-value", kind), minutes("High-value", kind)
    print(f"lieutenant on {kind} High-value: +${p * CFG['lt_bonus']:,.0f} a job (+${p * CFG['lt_bonus'] / m * 60:,.0f}/h); other syndicates' rep x{CFG['lt_rival']}")

print("\n== Cargo rules and bonuses (average pay against a job with neither) ==")


def run_scale(tier, kind, who):
    fast, smooth, unseen, crashes, late = CFG["players"][who]
    driven = kind in ("car", "van")
    total = 0.0
    for trait, n in CFG["cargo"][tier].items():
        scale, cut, floor, driven_only, cash = CFG["traits"][trait]
        if driven_only and not driven:
            continue
        kept = 1.0
        if trait == "fragile":
            kept = max(floor, 1 - cut * crashes)
        elif trait == "timed":
            kept = 1 - (1 - fast) * min(1 - floor, cut * late)
        total += n / 4 * (CFG["cash_terms"] if cash else 1) * (scale * kept - 1)
    bonus = CFG["bonus_share"] * (fast + unseen + (smooth if driven else 0))
    return (1 + total) * (1 + bonus)


print(f"{'kind':9}{'tier':12}" + "".join(f"{who:>10}" for who in CFG["players"]))
for kind in CFG["kinds"]:
    for tier in tiers_for(kind):
        print(f"{kind:9}{tier:12}" + "".join(f"{run_scale(tier, kind, who) - 1:+10.0%}" for who in CFG["players"]))


def streak_share(who):
    """What the pot adds on average, as a share of a job's pay."""
    start, first, step, most = CFG["streak"]
    lose, every = CFG["streak_players"][who]
    # walk one streak: it ends when it's collected, or when a job goes wrong first
    alive, jobs, pot, paid = 1.0, 0.0, 0.0, 0.0
    for n in range(1, every + 1):
        jobs += alive
        alive *= 1 - lose
        pot += min(most, first + (n - start) * step) if n >= start else 0
    paid = alive * pot
    return paid / jobs


print("\n== The hot streak (added to the average job's pay) ==")
for who in CFG["players"]:
    lose, every = CFG["streak_players"][who]
    print(f"{who:9} collects every {every} jobs, loses the pot on {lose:.0%} of jobs: +{streak_share(who):.1%}")



def surprise_share(who):
    """What surprises add on average, as a share of a road job's pay (before any fine)."""
    S = CFG["surprises"]
    keep, sell = CFG["surprise_players"][who]
    each = (S["reroute"], keep * S["chase"] - (1 - keep), sell * (S["offer"] - 1))
    return S["chance"] * sum(each) / 3


print("\n== Surprises (added to the average road job's pay) ==")
for who in CFG["players"]:
    keep, sell = CFG["surprise_players"][who]
    print(f"{who:9} keeps the cargo in {keep:.0%} of chases, sells to {sell:.0%} of buyers: {surprise_share(who):+.1%}")

print("\n== All of it, against what jobs paid before the loop rework ==")
print(f"{'kind':9}{'tier':12}" + "".join(f"{who:>10}" for who in CFG["players"]))
for kind in CFG["kinds"]:
    for tier in tiers_for(kind):
        lo, hi = CFG["tiers"][tier][0:2]
        base = (lo + hi) / 2 / CFG["old_pay"][tier]
        row = ""
        for who in CFG["players"]:
            trait = run_scale(tier, kind, who)
            fast, smooth, unseen, _, _ = CFG["players"][who]
            bonus = CFG["bonus_share"] * (fast + unseen + (smooth if kind in ("car", "van") else 0))
            # the pot's share is of the pay before bonuses
            total = trait / (1 + bonus) * (1 + bonus + streak_share(who) + (surprise_share(who) if kind in ("backpack", "car", "van") else 0))
            row += f"{base * total - 1:+10.0%}"
        print(f"{kind:9}{tier:12}{row}")

print("\n== Jobs with a friend ($/min, before bonuses; the friend's best solo job alongside) ==")
P = CFG["partners"]
KINDS = list(CFG["kinds"])


def best_rate(rank):
    """What a player of that rank makes a minute alone, at their best job."""
    return max(payout(t, k) / minutes(t, k) for k in KINDS if rank_index(CFG["kinds"][k][0]) <= rank_index(rank) for t in tiers_for(k))


# a partner along: more surprises, more of them chases, and somebody to shoot back (guess: half the
# chases that would have lost the cargo alone don't)
for who in CFG["players"]:
    S, (keep, sell) = CFG["surprises"], CFG["surprise_players"][who]
    kept = 1 - (1 - keep) / 2
    chases = P["chase_share"] + (1 - P["chase_share"]) / 3
    other = (1 - chases) / 2
    each = other * S["reroute"] + chases * (kept * S["chase"] - (1 - kept)) + other * sell * (S["offer"] - 1)
    print(f"{who:9} a chase on {P['surprise'] * chases:.0%} of jobs (alone {S['chance'] / 3:.0%}); surprises are worth {P['surprise'] * each:+.1%} of the pay (alone {surprise_share(who):+.1%})")

# a good team: what both get on top once they're a few jobs in (the table below is their first job)
t = P["team_max"]
print(f"a good team after {round(t / P['team_step']) + 1} jobs: host +{P['host'] + t:.0%} (first job +{P['host']:.0%}), partner {P['pay'] * (1 + t):.0%} of the job (first {P['pay']:.0%})")

print(f"{'host on':21}{'host':>7}{'+ friend':>9}" + "".join(f"{rank:>16}" for rank, _ in CFG["ranks"]))
for kind in KINDS:
    tier = tiers_for(kind)[-1]
    m = minutes(tier, kind)
    row = f"{kind:9}{tier:12}{payout(tier, kind) / m:7.0f}{payout(tier, kind) * (1 + P['host']) / m:9.0f}"
    for rank, _ in CFG["ranks"]:
        top = max(i for i, k in enumerate(KINDS) if rank_index(CFG["kinds"][k][0]) <= rank_index(rank))
        as_kind = KINDS[min(KINDS.index(kind), top + 1)]
        cut = P["pay"] * payout(tier, kind) * CFG["kinds"][as_kind][2] / CFG["kinds"][kind][2]
        rate = cut * min(1 / m, P["per_hour"] / 60)
        row += f"{rate:9.0f} ({rate / best_rate(rank):4.0%})"
    print(row)

# crews (Config.Partners.CrewScale): what each rider and the host make, and the crew all told, set
# against everyone running a job of their own
print(f"\n{'crew':6}{'each rider':>11}{'host +':>8}{'all told':>10}{'vs all solo':>13}")
for size in range(1, len(P["crew_scale"]) + 1):
    each = P["pay"] * P["crew_scale"][size - 1]
    host = P["host"] + P["host_extra"] * (size - 1)
    total = 1 + host + each * size
    print(f"{size + 1:<6}{each:11.0%}{host:8.0%}{total:10.0%}{total / (size + 1):13.0%}")

# the docks heist (Config.Heist): each one's even share against the top job their rank can run alone,
# for a crew that gets every crate out and for one that gets half
H = dict(crates=6, per_crate=2300, every=(20, 30))
hauler_top = payout("High-value", "van")
print(f"\n{'heist crew':12}{'all 6 each':>12}{'of a job':>10}{'3 crates each':>15}{'of a job':>10}")
for size in (2, 3, 4):
    full, half = H["crates"] * H["per_crate"] / size, H["crates"] / 2 * H["per_crate"] / size
    print(f"{size:<12}{full:12.0f}{full / hauler_top:10.1f}{half:15.0f}{half / hauler_top:10.1f}")
print(f"the whole load is {H['crates'] * H['per_crate'] / hauler_top:.1f} top Hauler jobs, once every {H['every'][0]}-{H['every'][1]} minutes at most")

# the plan (Config.Heist.Plan, Roles, QuietShare): what each choice leaves the crew, all told
PL = dict(car=4, plane=4, cop=1200, lookout=600, quiet=0.1, talker=0.1)
print(f"\n{'heist plan':34}{'crew total':>11}{'of a job':>10}")
for name, crates, extra, cost in (
    ("van, alarm, no help", 6, 0, 0),
    ("van, alarm, cop and lookout", 6, 0, PL["cop"] + PL["lookout"]),
    ("van, no alarm, talker", 6, 1, 0),
    ("van, no alarm, talker, all help", 6, 1, PL["cop"] + PL["lookout"]),
    ("car, alarm", PL["car"], 0, 0),
    ("car, no alarm, talker", PL["car"], 1, 0),
    # (from the airfield: no police cars, and nobody to talk to, so no talker's extra)
    ("plane, alarm", PL["plane"], 0, 0),
    ("plane, no alarm", PL["plane"], 2, 0),
):
    pay = crates * H["per_crate"] * ((1 + PL["quiet"]) * (1 + PL["talker"] if extra == 1 else 1) if extra else 1) - cost
    print(f"{name:34}{pay:11.0f}{pay / hauler_top:10.1f}")
