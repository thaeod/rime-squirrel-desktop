#include <algorithm>
#include <cstring>
#include <fstream>
#include <sstream>
#include <string>
#include <unordered_map>
#include <vector>
using namespace std;
struct Row {
  unsigned off;
  int weight;
  unsigned short src, len;
};
static vector<Row> rows;
static vector<char> buf;
static vector<int> hits;
static vector<int> owned;
static vector<string> labels;
static int fixedRows = 0, fixedBytes = 0;
extern "C" void freezeBase() {
  fixedRows = rows.size();
  fixedBytes = buf.size();
}
extern "C" void updateUser(const char *data) {
  rows.resize(fixedRows);
  buf.resize(fixedBytes);
  owned.clear();
  labels.clear();
  istringstream in(data);
  string line;
  int pos = 0;
  while (getline(in, line)) {
    istringstream a(line);
    string w, p, d, cat, weight, stamp, del;
    getline(a, w, '\t');
    getline(a, p, '\t');
    getline(a, d, '\t');
    getline(a, cat, '\t');
    getline(a, weight, '\t');
    getline(a, stamp, '\t');
    getline(a, del);
    int len = 0;
    for (unsigned char c : w)
      if ((c & 192) != 128)
        len++;
    string ab, all;
    bool start = true;
    for (char c : p) {
      if (c == ' ') {
        start = true;
        continue;
      }
      if (start)
        ab += c;
      start = false;
      all += c;
    }
    labels.push_back(cat);
    rows.push_back({(unsigned)buf.size(), atoi(weight.c_str()),
                    (unsigned short)(del == "0" ? 100 : 101),
                    (unsigned short)len});
    for (auto v : {&w, &p, &d, &ab, &all})
      buf.insert(buf.end(), v->c_str(), v->c_str() + v->size() + 1);
    owned.push_back(pos++);
  }
}

static unordered_map<string, string> keys, norm;
static const char *val(int id, int col) {
  auto p = buf.data() + rows[id].off;
  while (col-- > 0)
    p += strlen(p) + 1;
  return p;
}
extern "C" void initIndex(const char *codes) {
  rows.clear();
  hits.clear();
  buf.clear();
  keys.clear();
  norm.clear();
  ifstream f(codes);
  string s, d;
  while (f >> s >> d)
    keys[s] = d;
}
static string flat(string s) {
  static const vector<pair<string, string>> tone = {
      {"āáǎà", "a"}, {"ēéěè", "e"},  {"īíǐì", "i"}, {"ōóǒò", "o"},
      {"ūúǔù", "u"}, {"üǖǘǚǜ", "v"}, {"ńňǹ", "n"},  {"ḿ", "m"}};
  string r;
  for (size_t i = 0; i < s.size();) {
    unsigned char a = s[i];
    if (a < 128) {
      if (a >= 'a' && a <= 'z')
        r += a;
      i++;
      continue;
    }
    size_t n = a < 224 ? 2 : 3;
    auto u = s.substr(i, n);
    i += n;
    for (auto &x : tone)
      if (x.first.find(u) != string::npos) {
        r += x.second;
        break;
      }
  }
  return r;
}
extern "C" int loadSource(const char *path, int src, int yaml) {
  ifstream f(path);
  if (!f)
    return -1;
  string l;
  int n = 0;
  while (getline(f, l)) {
    if (yaml) {
      if (l.substr(0, 3) == "...")
        yaml = 0;
      continue;
    }
    if (l.empty() || l[0] == '#')
      continue;
    auto a = l.find('\t');
    auto b = l.find('\t', a + 1);
    if (a == string::npos || a == 0)
      continue;
    string w = l.substr(0, a), p = l.substr(a + 1, b - a - 1);
    if (p.empty())
      continue;
    int wt = b == string::npos ? -1 : atoi(l.c_str() + b + 1);
    if (src <= 2 && wt <= 0)
      continue;
    string x, py, d, abbr, all;
    bool ok = true;
    size_t i = 0;
    while (i < p.size()) {
      auto j = p.find(' ', i);
      auto raw = p.substr(i, j - i);
      auto it = norm.find(raw);
      if (it == norm.end())
        it = norm.emplace(raw, flat(raw)).first;
      auto &k = it->second;
      if (!k.empty()) {
        if (!py.empty())
          py += ' ';
        py += k;
        all += k;
        abbr += k[0];
        auto c = keys.find(k);
        if (c == keys.end())
          ok = false;
        else
          d += c->second;
      }
      if (j == string::npos)
        break;
      i = j + 1;
    }
    if (!ok)
      d.clear();
    int length = 0;
    for (unsigned char c : w)
      if ((c & 192) != 128)
        length++;
    rows.push_back({(unsigned)buf.size(), wt, (unsigned short)src,
                    (unsigned short)length});
    for (auto v : {&w, &py, &d, &abbr, &all})
      buf.insert(buf.end(), v->c_str(), v->c_str() + v->size() + 1);
    n++;
  }
  return n;
}
extern "C" int searchIndex(int source, const char *category, const char *term,
                           int length, int col, int desc) {
  hits.clear();
  bool han = (unsigned char)term[0] >= 128;
  for (int i = 0; i < (int)rows.size(); i++) {
    auto &r = rows[i];
    if (source == 0 && r.src == 101)
      continue;
    if (source > 0 && r.src != source)
      continue;
    if (*category &&
        (r.src != 100 || labels[i - fixedRows].find(category) == string::npos))
      continue;
    if (length && min(8, int(r.len)) != length)
      continue;
    if (term[0] &&
        (han ? !strstr(val(i, 0), term)
             : (!strstr(val(i, 4), term) && !strstr(val(i, 2), term) &&
                !strstr(val(i, 3), term))))
      continue;
    hits.push_back(i);
  }
  if (col < 0 && source == 0) {
    auto m = lower_bound(hits.begin(), hits.end(), fixedRows);
    rotate(hits.begin(), m, hits.end());
  }
  if (col >= 0)
    sort(hits.begin(), hits.end(), [=](int a, int b) {
      if (col == 4 && a >= fixedRows && b >= fixedRows &&
          labels[a - fixedRows] != labels[b - fixedRows])
        return desc ? labels[a - fixedRows] > labels[b - fixedRows]
                    : labels[a - fixedRows] < labels[b - fixedRows];
      int cmp = col == 4   ? rows[a].src - rows[b].src
                : col == 5 ? rows[a].len - rows[b].len
                : col == 6 ? rows[a].weight - rows[b].weight
                           : strcmp(val(a, col == 0 ? 1 : col),
                                    val(b, col == 0 ? 1 : col));
      return cmp == 0 ? a < b : desc ? cmp > 0 : cmp < 0;
    });
  return (int)hits.size();
}
extern "C" const char *resultAt(int index) {
  static thread_local string r;
  auto id = hits.at(index);
  auto &a = rows[id];
  r = to_string(a.src) + "\t" + val(id, 0) + "\t" + val(id, 1) + "\t" +
      val(id, 2) + "\t" + val(id, 3) + "\t" + to_string(a.len) + "\t" +
      to_string(a.weight) + "\t" + to_string(id - fixedRows);
  return r.c_str();
}
