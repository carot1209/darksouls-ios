#include "cai_dat.h"

#include <cstdlib>
#include <sstream>

#include "cai_dat_bang.h"

std::string ApCaiDat(const std::function<int(const char*)>& doc) {
  std::string ra = "cai dat:";
  for (const MucCaiDat& m : kCaiDat) {
    int v = doc(m.khoa);
    // Giá trị lạ (bản cũ để lại) thì về mặc định.
    if (v < 0 || v >= 8 || !m.bien[v]) v = m.mac_dinh;
    std::istringstream tung(m.bien[v]);
    for (std::string b; tung >> b;) {
      const size_t e = b.find('=');
      setenv(b.substr(0, e).c_str(), b.substr(e + 1).c_str(), 1);
    }
    ra += ' ';
    ra += m.khoa;
    ra += '=';
    ra += std::to_string(v);
  }
  return ra;
}
