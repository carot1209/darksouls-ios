#!/usr/bin/env python3
"""Kèm dữ liệu game vào IPA của ghep_ipa.sh, thành một IPA khoảng 3,9 GB cài là chơi. Chạy trên Windows (đọc đĩa nhanh hơn WSL).
  python -X utf8 kem_du_lieu.py <IPA nhỏ> <thư mục game> <IPA ra>
Dữ liệu nằm ở DarkSouls.app/DuLieu. Chỉ lấy đúng các file game cần, không lấy Steam API, công cụ hay file lạ trong thư mục
game. Gói dữ liệu và phim đã nén sẵn (nén nữa bớt 1-2%) nên cất nguyên. Đọc lại IPA và so mã băm từng file với nguồn
rồi mới đặt tên chính thức. IPA này chứa trọn game: không chia sẻ."""
import hashlib, os, shutil, sys, zipfile

CAN = ["DARKSOULS.exe", "fmod_event.dll"] + [f"dvdbnd{i}.{d}" for i in range(4) for d in ("bdt", "bhd5")] + \
      [f"movWW/frpg_{t}.wmv" for t in ("title", "opening", "goodending")]
DICH = "Payload/DarkSouls.app/DuLieu/"
C = 8 << 20


def main():
    nho, game, ra = sys.argv[1:]
    thieu = [t for t in CAN if not os.path.isfile(os.path.join(game, t))]
    if thieu:
        sys.exit(f"LỖI: thư mục game thiếu {thieu}")
    tam, goc = ra + ".dang_dong", {}
    shutil.copyfile(nho, tam)
    with zipfile.ZipFile(tam, "a", compresslevel=6) as z:
        truoc = z.namelist()
        for d in (DICH, DICH + "movWW/"):
            i = zipfile.ZipInfo(d, (2026, 1, 1, 0, 0, 0))
            i.create_system, i.external_attr = 3, 0o40755 << 16 | 0x10
            z.writestr(i, b"")
        for t in CAN:
            i = zipfile.ZipInfo(DICH + t, (2026, 1, 1, 0, 0, 0))
            i.compress_type = zipfile.ZIP_DEFLATED if t.endswith((".exe", ".dll")) else zipfile.ZIP_STORED
            i.create_system, i.external_attr = 3, 0o100644 << 16
            i.file_size = os.path.getsize(os.path.join(game, t))
            h = hashlib.sha256()
            with open(os.path.join(game, t), "rb") as f, z.open(i, "w") as r:
                while d := f.read(C):
                    h.update(d)
                    r.write(d)
            goc[DICH + t] = h.hexdigest()
    with zipfile.ZipFile(tam) as z, zipfile.ZipFile(nho) as n:
        sai = [t for t in truoc if z.read(t) != n.read(t)]
        for t in goc:
            h = hashlib.sha256()
            with z.open(t) as f:
                while d := f.read(C):
                    h.update(d)
            if h.hexdigest() != goc[t]:
                sai.append(t)
        if sai or len(z.namelist()) != len(set(z.namelist())):
            sys.exit(f"LỖI: IPA khác nguồn: {sai}")
    os.replace(tam, ra)
    print(f"{len(truoc)} mục của app + {len(goc)} file dữ liệu, so lại với nguồn đúng hết: {os.path.getsize(ra) / 1e9:.2f} GB")


main()
