#include <cassert>
#include <cstdio>
#include <fstream>
#include <sstream>
#include <string>
extern "C" {
#include "index.h"
}
int main() {
  initIndex("Resources/codes.tsv");
  freezeBase();
  std::ifstream f("Resources/geo.tsv");
  std::string l, b;
  while (getline(f, l))
    b += l + "\t地名\t1\t0\t0\n";
  updateUser(b.c_str());
  for (int d = 0; d < 2; d++) {
    auto n = searchIndex(100, "地名", "", 0, 1, d);
    assert(n == 2721);
    std::string last;
    for (int i = 0; i < n; i++) {
      std::istringstream a(resultAt(i));
      std::string s;
      for (int k = 0; k < 3; k++)
        getline(a, s, '\t');
      if (i > 0)
        assert(d ? last >= s : last <= s);
      last = s;
    }
    printf("validated %d rows direction %d\n", n, d);
  }

  updateUser("补词\tbu ci\tbuci\t手动添加\t90\t0\t0\n北京\tbei "
             "jing\tbwjk\t地名\t1\t0\t1\n");
  assert(searchIndex(0, "", "", 0, -1, 0) == 1);
  assert(searchIndex(101, "", "北京", 0, -1, 0) == 1);
  assert(searchIndex(100, "手动添加", "bc", 2, -1, 0) == 1);
  assert(searchIndex(100, "手动添加", "buci", 2, -1, 0) == 1);
  assert(searchIndex(100, "地名", "", 0, -1, 0) == 0);
  puts("Search and trash checks passed.");
}
