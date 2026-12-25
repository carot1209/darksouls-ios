"""Vẽ các hình trong ios/vo/hinh_nut.h ra một trang HTML để xem trên PC:  python tools/ios/xem_nut.py <tệp ra.html>"""
import pathlib
import re
import sys

NGUON = pathlib.Path(__file__).resolve().parents[2] / "ios" / "vo" / "hinh_nut.h"


def svg(hinh):
    lop, ra = [], []
    for m in re.finditer(r"(F|E|S [\d.]+) ([^FES]+)", hinh):
        duong = re.sub(r"O ([\d.]+) ([\d.]+) ([\d.]+)",
                       lambda o: "M {0} {1} A {2} {2} 0 1 0 {3} {1} A {2} {2} 0 1 0 {0} {1} Z".format(
                           float(o[1]) - float(o[3]), o[2], o[3], float(o[1]) + float(o[3])), m[2])
        if m[1] == "E":
            lop[-1][1] += " " + duong
        else:
            lop.append([m[1], duong])
    for kieu, duong in lop:
        if kieu == "F":
            ra.append(f'<path d="{duong}" fill="#fff" fill-rule="evenodd"/>')
        else:
            ra.append(f'<path d="{duong}" fill="none" stroke="#fff" stroke-width="{kieu[2:]}" '
                      'stroke-linecap="round" stroke-linejoin="round"/>')
    return "".join(ra)


def main():
    s = re.sub(r'"\s*\n\s*"', "", NGUON.read_text(encoding="utf-8"))
    o = []
    for ten, hinh in re.findall(r'\{"(\w+)", "([^"]+)"\}', s):
        for co in (120, 60):
            o.append(f'<svg width="{co}" height="{co}" viewBox="0 0 60 60"><circle cx="30" cy="30" r="28.5" fill="#0f0f0f" '
                     f'fill-opacity=".45" stroke="#fff" stroke-opacity=".75" stroke-width="1.6"/><g transform="translate(15.6 7) '
                     f'scale(1.2)">{svg(hinh)}</g><text x="30" y="49.5" fill="#fff" font-family="Arial" font-weight="700" '
                     f'font-size="11" text-anchor="middle">{ten}</text></svg>')
    pathlib.Path(sys.argv[1]).write_text(
        '<body style="background:#5a5348;margin:16px;width:960px">' + "".join(o), encoding="utf-8")


main()
