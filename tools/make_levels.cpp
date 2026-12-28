// Maakt levels die echt een puzzel zijn: vol veld, en vaak moet er eerst iemand opzij.
//   g++ -O2 -std=c++17 -o /tmp/make_levels tools/make_levels.cpp && /tmp/make_levels levels 2 100
// Regels gelijk aan core/rules.gd. Vastlopen kan nooit: schuiven kan altijd terug en iemand die weg is, geeft alleen ruimte.
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <functional>
#include <random>
#include <string>
#include <unordered_set>
#include <vector>
using namespace std;
typedef uint64_t U;
int W = 6, H = 8;           // grote levels 7 bij 9
const int DX[4] = {0, 1, 0, -1}, DY[4] = {-1, 0, 1, 0};
const char* LET = "RBYGPK";
const int LOOK = 40;       // zoveel standen mag de zoektocht per keer kosten, dan kan het spel het ook narekenen
mt19937 rng;
int rnd(int a, int b) { return a + int(rng() % unsigned(b - a + 1)); }

struct Shape { vector<pair<int, int>> c; int w, h; U m; };
vector<Shape> SH;
vector<int> SMALL, BIG;
void shapes() {
    SH.clear(); SMALL.clear(); BIG.clear();
    vector<vector<pair<int, int>>> base = {{{0,0}}, {{0,0},{1,0}}, {{0,0},{1,0},{2,0}}, {{0,0},{1,0},{0,1}}, {{0,0},{1,0},{0,1},{1,1}},
        {{0,0},{1,0},{2,0},{0,1}}, {{0,0},{1,0},{2,0},{2,1}}, {{0,0},{1,0},{2,0},{1,1}}, {{0,0},{1,0},{1,1},{2,1}}, {{1,0},{2,0},{0,1},{1,1}}};
    for (auto b : base) {
        for (int t = 0; t < 4; t++) {
            int mx = 9, my = 9;
            for (auto& p : b) { p = {-p.second, p.first}; mx = min(mx, p.first); my = min(my, p.second); }
            for (auto& p : b) p = {p.first - mx, p.second - my};
            sort(b.begin(), b.end(), [](auto a, auto c) { return a.second != c.second ? a.second < c.second : a.first < c.first; });
            Shape s; s.c = b; s.w = s.h = 1; s.m = 0;
            for (auto p : b) { s.w = max(s.w, p.first + 1); s.h = max(s.h, p.second + 1); s.m |= U(1) << (p.second * W + p.first); }
            bool had = false;
            for (auto& o : SH) had |= o.c == s.c;
            if (!had) { SH.push_back(s); (b.size() > 3 ? BIG : SMALL).push_back(int(SH.size()) - 1); }
        }
    }
}

struct Block { int kind, shape, x, y, wait = 0, axis = 0, under = -1; };
struct Gate { int side, from, kind, wait = 0, wide = 2; };
struct Level {
    vector<Block> b; vector<Gate> g; U walls = 0;
    vector<pair<int, int>> cases;                       // vak, weg na zoveel groepen
    U solid(int gone) const { U o = walls; for (auto& c : cases) if (c.second > gone) o |= U(1) << c.first; return o; }
};
struct State { vector<signed char> p; vector<signed char> kind, under; int gone = 0; };   // p = y*W+x, -1 = weg

struct Solver {
    const Level& l;
    vector<array<int, 3>> steps;                // groep, plek, opzij
    int aside = 0, deep = 0, most = 0, nodes = 0;
    double choice = 0;
    Solver(const Level& l) : l(l) {}
    static U mask(int s, int p) { return SH[s].m << p; }
    U grid(const State& s) const {
        U o = l.solid(s.gone);
        for (size_t i = 0; i < l.b.size(); i++) if (s.p[i] >= 0) o |= mask(l.b[i].shape, s.p[i]);
        return o;
    }
    bool locked(const State& s, int i) const { return l.b[i].wait > s.gone; }
    int out(const State& s, int i, int p, U other) const {
        const Shape& h = SH[l.b[i].shape];
        int x = p % W, y = p / W;
        for (size_t g = 0; g < l.g.size(); g++) {
            const Gate& t = l.g[g];
            if (t.kind != s.kind[i] || t.wait > s.gone) continue;
            int from = t.side % 2 ? y : x, wide = t.side % 2 ? h.h : h.w;
            if (from < t.from || from + wide > t.from + t.wide) continue;
            int gap = t.side == 0 ? y : t.side == 1 ? W - h.w - x : t.side == 2 ? H - h.h - y : x;
            if (gap) continue;
            bool ok = true;
            for (auto c : h.c)
                for (int a = c.first + x, b = c.second + y; a >= 0 && b >= 0 && a < W && b < H; a += DX[t.side], b += DY[t.side])
                    ok &= !(other >> (b * W + a) & 1);
            if (ok) return int(g);
        }
        return -1;
    }
    int reach(const State& s, int i, U other, int* list) const {
        const Shape& h = SH[l.b[i].shape];
        U seen = U(1) << s.p[i];
        int n = 0;
        list[n++] = s.p[i];
        for (int k = 0; k < n; k++)
            for (int d = 0; d < 4; d++) {
                if ((l.b[i].axis == 1 && DY[d]) || (l.b[i].axis == 2 && DX[d])) continue;
                int x = list[k] % W + DX[d], y = list[k] / W + DY[d];
                if (x < 0 || y < 0 || x + h.w > W || y + h.h > H) continue;
                int q = y * W + x;
                if (seen >> q & 1 || h.m << q & other) continue;
                seen |= U(1) << q;
                list[n++] = q;
            }
        return n;
    }
    void take(State& s, int i) const {
        s.gone++;
        if (s.under[i] >= 0) { s.kind[i] = s.under[i]; s.under[i] = -1; } else s.p[i] = -1;
    }
    void let_go(State& s) const {
        for (bool again = true; again;) {
            again = false;
            U all = grid(s);
            for (size_t i = 0; i < l.b.size() && !again; i++)
                if (s.p[i] >= 0 && !locked(s, i) && out(s, i, s.p[i], all & ~mask(l.b[i].shape, s.p[i])) >= 0) { take(s, i); again = true; }
        }
    }
    int easy(const State& s, int* who, int* to) const {
        int list[64], n = 0;
        U all = grid(s);
        for (size_t i = 0; i < l.b.size(); i++) {
            if (s.p[i] < 0 || locked(s, i)) continue;
            U other = all & ~mask(l.b[i].shape, s.p[i]);
            int c = reach(s, i, other, list);
            for (int k = 0; k < c; k++) if (out(s, i, list[k], other) >= 0) { if (!n) { *who = int(i); *to = list[k]; } n++; break; }
        }
        return n;
    }
    State begin() const {
        State s;
        for (auto& b : l.b) { s.p.push_back(b.y * W + b.x); s.kind.push_back(b.kind); s.under.push_back(b.under); }
        return s;
    }
    // Telkens de kortste manier om weer iemand weg te krijgen.
    bool run(int limit) {
        State s = begin();
        while (true) {
            let_go(s);
            bool done = true;
            for (int p : s.p) done &= p < 0;
            if (done) return true;
            int who, to, n = easy(s, &who, &to);
            if (n) {
                choice += n - 1;
                steps.push_back({who, to, 0});
                s.p[who] = to;
                continue;
            }
            struct Node { vector<signed char> p; int from, who, to, depth; };
            vector<Node> open = {{s.p, -1, 0, 0, 0}};
            unordered_set<string> seen = {string(s.p.begin(), s.p.end())};
            int found = -1, list[64];
            for (size_t k = 0; k < open.size() && found < 0; k++) {
                if (int(k) > limit) return false;
                nodes = max(nodes, int(k));
                State t = s;
                t.p = open[k].p;
                U all = grid(t);
                for (size_t i = 0; i < l.b.size() && found < 0; i++) {
                    if (t.p[i] < 0 || locked(t, i)) continue;
                    int c = reach(t, i, all & ~mask(l.b[i].shape, t.p[i]), list), was = t.p[i];
                    for (int j = 1; j < c; j++) {
                        t.p[i] = list[j];
                        if (!seen.insert(string(t.p.begin(), t.p.end())).second) continue;
                        open.push_back({t.p, int(k), int(i), list[j], open[k].depth + 1});
                        if (easy(t, &who, &to)) { found = int(open.size()) - 1; break; }
                    }
                    t.p[i] = was;
                }
            }
            if (found < 0) return false;
            int d = open[found].depth;
            aside += d; deep += d - 1; most = max(most, d);
            size_t at = steps.size();
            for (int k = found; k > 0; k = open[k].from) steps.insert(steps.begin() + at, {open[k].who, open[k].to, 1});
            s.p = open[found].p;
        }
    }
};

struct Plan { int cells, aside, walls, locks, ties, doubles, shut, loose, cases, narrow; };

// Elk tiental begint lichter met iets nieuws en eindigt zwaar; na level 60 komt alles door elkaar.
// Vanaf 20 is elk vijfde level groot; na 50 ook de levels op een 8, na 100 op een 3, na 200 op een 7.
bool large(int id) { return id >= 20 && (id % 5 == 0 || (id > 50 && id % 10 == 8) || (id > 100 && id % 10 == 3) || (id > 200 && id % 10 == 7)); }

Plan plan(int id) {
    static const int CELLS[] = {0, 0, 22, 26, 28, 30, 31, 32, 32, 33, 35}, ASIDE[] = {0, 0, 1, 2, 2, 3, 3, 4, 4, 4, 6};
    static const int WAVE[] = {-2, -1, 0, 0, 2, -1, 0, 1, 0, 3};
    static const int EXTRA[][5] = {{0,0,0,0,0}, {2,0,0,0,0}, {0,0,3,0,0}, {2,0,0,2,0}, {2,0,0,0,2}, {0,2,3,0,0}, {3,0,0,2,1}, {0,2,0,2,0}, {2,0,3,0,2}, {2,1,2,2,1}};
    // Vanaf 101 kisten, vanaf 151 smalle poorten: bakken, sloten, pijlen, dubbel, poort dicht, kisten, smal.
    static const int LATER[][7] = {{0,0,0,0,0,3,0}, {1,0,2,0,0,2,0}, {0,2,0,0,0,3,0}, {1,0,0,2,0,2,0}, {2,0,0,0,2,2,0},
        {1,0,0,0,0,0,1}, {0,0,3,0,0,0,2}, {0,2,0,0,0,2,1}, {1,0,0,2,0,0,2}, {0,0,2,0,2,2,1},
        {2,1,2,0,0,2,1}, {1,0,2,2,0,2,1}, {1,2,0,0,2,2,1}, {0,1,2,2,1,2,1}, {1,1,2,2,1,2,2}};
    if (id <= 10) return {CELLS[id], ASIDE[id], 0, 0, 0, 0, 0, id < 5 ? 1 : 0, 0, 0};
    int ten = (id - 1) / 10, kind = min(ten, 9), p = (id - 1) % 10;
    Plan q = {36 + (p == 9), 5 + WAVE[p] + (ten < 10 ? min(ten / 3, 2) : 3), EXTRA[kind][0], EXTRA[kind][1], EXTRA[kind][2], EXTRA[kind][3], EXTRA[kind][4], 0, 0, 0};
    if (ten >= 10) {
        const int* e = LATER[(ten - 10) % 15];
        q.walls = e[0]; q.locks = e[1]; q.ties = e[2]; q.doubles = e[3]; q.shut = e[4]; q.cases = e[5]; q.narrow = e[6];
    }
    if (ten == 1 && p >= 5) { q.walls = 0; q.locks = 1 + (p > 6); }      // 11 leert de bakken, 16 het slot
    if (p == 0 && ten > 1 && ten < 10) { if (q.ties + q.doubles + q.shut) q.walls = q.locks = 0; q.shut = min(q.shut, 1); }
    // Groot veld: 15 vakken meer, en ook flink meer groepen en bakken en vaker iemand opzij.
    if (large(id)) { q.cells += 16; q.walls += 2; q.aside += 1; if (ten > 4) q.locks = max(q.locks, 1); }
    q.cells -= q.walls + (q.cases + 1) / 2 + q.narrow + q.doubles + q.shut + (q.ties > 0);
    return q;
}

struct Maker {
    Plan q;
    bool fits_gate(int s, const Gate& g) { return (g.side % 2 ? SH[s].h : SH[s].w) <= g.wide; }
    U grid(const Level& l, int but = -1) {
        U o = l.solid(0);
        for (int i = 0; i < int(l.b.size()); i++) if (i != but) o |= Solver::mask(l.b[i].shape, l.b[i].y * W + l.b[i].x);
        return o;
    }
    // Zet groep i (of een nieuwe) ergens neer; een pijlgroep staat recht voor zijn poort.
    bool place(Level& l, int i, int kind, bool tied, bool keep_shape) {
        U o = grid(l, i);
        for (int n = 0; n < 40; n++) {
            Block b = l.b[i];
            b.kind = kind;
            Gate* g = nullptr;
            for (auto& t : l.g) if (t.kind == kind) g = &t;
            if (!keep_shape || n > 20) b.shape = rnd(0, 99) < 45 ? BIG[rnd(0, int(BIG.size()) - 1)] : SMALL[rnd(0, int(SMALL.size()) - 1)];
            const Shape& h = SH[b.shape];
            if (!fits_gate(b.shape, *g)) continue;
            b.x = rnd(0, W - h.w); b.y = rnd(0, H - h.h);
            b.axis = 0;
            if (tied) {
                b.axis = g->side % 2 ? 1 : 2;
                (g->side % 2 ? b.y : b.x) = g->from + rnd(0, g->wide - (g->side % 2 ? h.h : h.w));
                if (b.x + h.w > W || b.y + h.h > H) continue;
            }
            if (b.under >= 0) {
                bool ok = b.under != b.kind;
                for (auto& t : l.g) if (t.kind == b.under) ok &= fits_gate(b.shape, t);
                if (!ok) continue;
            }
            if (h.m << (b.y * W + b.x) & o) continue;
            l.b[i] = b;
            return true;
        }
        return false;
    }
    bool start(Level& l) {
        l = Level();
        int sides[] = {2, 0, 1, 3, 2, 0}, colors[] = {0, 1, 2, 3, 4, 5};
        shuffle(colors, colors + 6, rng);
        for (int i = 0; i < 6; i++)
            for (int n = 0; n < 40; n++) {
                int f = sides[i] % 2 ? rnd(1, H - 3) : rnd(0, W - 2);
                bool ok = true;
                for (auto& g : l.g) ok &= g.side != sides[i] || abs(g.from - f) >= 3;
                if (ok) { l.g.push_back({sides[i], f, colors[i]}); break; }
            }
        if (l.g.size() < 6) return false;
        while (__builtin_popcountll(l.walls) < q.walls) l.walls |= U(1) << (rnd(1, H - 2) * W + rnd(0, W - 1));
        for (int n = 0; n < q.narrow; n++) l.g[1 + 2 * n].wide = 1;
        while (int(l.cases.size()) < q.cases) {
            int c = rnd(0, H - 1) * W + rnd(0, W - 1);
            if (!(l.solid(0) >> c & 1)) l.cases.push_back({c, rnd(2, 4 + 2 * int(l.cases.size()))});
        }
        for (int n = 0; n < 200; n++) {
            int have = __builtin_popcountll(grid(l) & ~l.solid(0));
            if (have >= q.cells) break;
            l.b.push_back(Block());
            l.b.back().shape = 0;
            int i = int(l.b.size()) - 1;
            if (!place(l, i, l.g[i % 6].kind, i < q.ties, false)) l.b.pop_back();
        }
        if (int(l.b.size()) < 6 + q.locks + q.doubles) return false;
        for (int n = 0; n < q.locks; n++) l.b[q.ties + n].wait = rnd(2, 3 + n * 2);
        for (int n = 0; n < q.doubles; n++) {
            Block& b = l.b[q.ties + q.locks + n];
            for (int k = 0; k < 20 && b.under < 0; k++) {
                Gate& g = l.g[rnd(0, 5)];
                if (g.kind != b.kind && fits_gate(b.shape, g)) b.under = g.kind;
            }
            if (b.under < 0) return false;
        }
        for (int n = 0; n < q.shut; n++) l.g[n * 2 + rnd(0, 1)].wait = rnd(2, 4 + n * 2);
        return true;
    }
    double worth(const Level& l, Solver& s) {
        State b = s.begin();
        U all = s.grid(b);
        for (size_t i = 0; i < l.b.size(); i++) if (s.out(b, int(i), b.p[i], all & ~Solver::mask(l.b[i].shape, b.p[i])) >= 0) return -1e9;
        int colors = 0, a, c;
        for (auto& x : l.b) colors |= 1 << x.kind;
        if (colors != 63) return -1e9;
        int loose = s.easy(b, &a, &c);
        if (loose < q.loose) return -1e9;
        // Hoe ver de zoektocht komt, wijst de weg naar een oplossing.
        if (!s.run(LOOK)) return -250 + 5.0 * min(40, int(s.steps.size())) - 3.0 * max(0, int(l.b.size()) - (W > 6 ? 21 : 14)) - 2.0 * abs(__builtin_popcountll(all & ~l.solid(0)) - q.cells);
        int cells = __builtin_popcountll(all & ~l.solid(0));
        return 100 - 9.0 * abs(s.aside - q.aside) - 2.2 * s.choice - 2.0 * max(0, loose - 2) - 2.0 * abs(cells - q.cells) + 1.5 * min(s.deep, 3) - 8.0 * max(0, s.most - 3) - 2.5 * max(0, int(l.b.size()) + q.doubles - (q.cells < 32 ? 10 : W > 6 ? 20 : 13));
    }
    Level make(double seconds, double* score) {
        auto t0 = chrono::steady_clock::now();
        auto spent = [&] { return chrono::duration<double>(chrono::steady_clock::now() - t0).count(); };
        Level best; *score = -1e9;
        while (spent() < seconds) {
            Level l;
            if (!start(l)) continue;
            Solver s0(l);
            double now = worth(l, s0);
            const int N = 4000;
            for (int n = 0; n < N && spent() < seconds; n++) {
                Level t = l;
                int i = rnd(0, int(t.b.size()) - 1), what = rnd(0, 9);
                Block& b = t.b[i];
                bool plain = !b.wait && !b.axis && b.under < 0;
                if (what < 5) { if (!place(t, i, b.kind, b.axis > 0, true)) continue; }
                else if (what < 7) { if (!place(t, i, l.g[rnd(0, 5)].kind, b.axis > 0, false)) continue; }
                else if (what == 7) { t.b.push_back(Block()); if (!place(t, int(t.b.size()) - 1, l.g[rnd(0, 5)].kind, false, false)) continue; }
                else if (what == 8) { if (!plain || t.b.size() < 7) continue; t.b.erase(t.b.begin() + i); }
                else {
                    int j = rnd(0, int(t.b.size()) - 1);         // twee kleuren wisselen
                    if (t.b[j].axis || b.axis || b.under >= 0 || t.b[j].under >= 0) continue;
                    bool ok = true;
                    for (auto& g : t.g) { if (g.kind == t.b[j].kind) ok &= fits_gate(b.shape, g); if (g.kind == b.kind) ok &= fits_gate(t.b[j].shape, g); }
                    if (!ok) continue;
                    swap(b.kind, t.b[j].kind);
                }
                Solver s(t);
                double v = worth(t, s), heat = 6.0 * (1.0 - double(n) / N) + .1;
                if (v >= now || exp((v - now) / heat) > rnd(0, 9999) / 1e4) { l = t; now = v; }
                if (now > *score) { *score = now; best = l; }
            }
        }
        return best;
    }
};

int main(int argc, char** argv) {
    string dir = argv[1];
    int from = atoi(argv[2]), to = atoi(argv[3]), skip = argc > 4 ? atoi(argv[4]) : 1;
    double seconds = argc > 5 ? atof(argv[5]) : 6;
    for (int id = from; id <= to; id += skip) {
        rng.seed(7000 + id);
        W = large(id) ? 7 : 6; H = large(id) ? 9 : 8;
        shapes();
        Maker m; m.q = plan(id);
        double score;
        Level l = m.make(seconds, &score);
        for (int again = 0; again < 12 && score < 90; again++) {
            double other;
            if (score < 0) m.q.cells -= 1;             // te vol om op te lossen
            Level t = m.make(seconds, &other);
            if (other > score) { score = other; l = t; }
        }
        Solver s(l);
        if (score < 0 || !s.run(LOOK)) { printf("level %d niet gelukt\n", id); return 1; }
        int leave = int(s.steps.size()) - s.aside;
        // Kijken en slepen, plus nadenken voor elke keer opzij. In het begin wat ruimer, zware levels krapper.
        double part = min(1.0, id / 30.0), hard = id < 10 || id % 5 ? 1 : id % 10 ? .93 : .88;
        double t = (12 + (2.9 - .5 * part) * leave + (6.5 - 1.5 * part) * s.aside) * hard;
        int time = int(ceil(t / 5)) * 5;            // ruim; tools/retime.gd maakt het daarna krap
        string o = "{\"blocks\":[";
        char x[200];
        for (size_t i = 0; i < l.b.size(); i++) {
            Block& b = l.b[i];
            o += i ? ",[\"" : "[\""; o += LET[b.kind]; o += "\",[";
            for (size_t c = 0; c < SH[b.shape].c.size(); c++) { snprintf(x, 200, "%s[%d,%d]", c ? "," : "", SH[b.shape].c[c].first, SH[b.shape].c[c].second); o += x; }
            snprintf(x, 200, "],%d,%d", b.x, b.y); o += x;
            if (b.wait || b.axis || b.under >= 0) { snprintf(x, 200, ",%d", b.wait); o += x; }
            if (b.axis || b.under >= 0) { o += ",\""; o += b.axis ? (b.axis == 1 ? '-' : '|') : LET[b.under]; o += "\""; }
            o += "]";
        }
        o += "],\"gates\":[";
        for (size_t i = 0; i < l.g.size(); i++) {
            snprintf(x, 200, "%s[%d,%d,\"%c\"", i ? "," : "", l.g[i].side, l.g[i].from, LET[l.g[i].kind]); o += x;
            if (l.g[i].wait || l.g[i].wide < 2) { snprintf(x, 200, ",%d", l.g[i].wait); o += x; }
            if (l.g[i].wide < 2) o += ",1";
            o += "]";
        }
        snprintf(x, 200, "],\"time\":%d", time); o += x;
        if (W > 6) { snprintf(x, 200, ",\"size\":[%d,%d]", W, H); o += x; }
        if (l.walls || !l.cases.empty()) {
            o += ",\"walls\":[";
            bool first = true;
            for (int p = 0; p < W * H; p++) if (l.walls >> p & 1) { snprintf(x, 200, "%s[%d,%d]", first ? "" : ",", p % W, p / W); o += x; first = false; }
            for (auto& c : l.cases) { snprintf(x, 200, "%s[%d,%d,%d]", first ? "" : ",", c.first % W, c.first / W, c.second); o += x; first = false; }
            o += "]";
        }
        o += "}";
        snprintf(x, 200, "%s/level_%03d.json", dir.c_str(), id);
        FILE* f = fopen(x, "w"); fputs(o.c_str(), f); fclose(f);
        printf("%3d: %2d groepen, %2d vakken, %2d weg, %2d opzij (doel %d), diep %d, keuze %.1f, zoek %d, %d s, score %.0f\n", id, int(l.b.size()),
            __builtin_popcountll(m.grid(l) & ~l.solid(0)), leave, s.aside, m.q.aside, s.most, s.choice / leave, s.nodes, time, score);
        fflush(stdout);
    }
}
