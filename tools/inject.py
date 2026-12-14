#!/usr/bin/env python3
"""inject.py —— 把 libh2cheat.dylib 注入 IPA（Windows / macOS / Linux 通用，只依赖 lief）

用法：
    python inject.py <原始.ipa> <libh2cheat.dylib> <输出.ipa> [--strip-signature]

做的事：
    1. 取出 Payload/<App>.app/<App> 主可执行文件
    2. LIEF 往 LoadCommands 里插一条 LC_LOAD_DYLIB:
         @executable_path/Frameworks/libh2cheat.dylib
    3. 把 dylib 放进 Payload/<App>.app/Frameworks/
    4. 重新打包成 IPA（交给全能签签名）
"""
import os
import shutil
import sys
import tempfile
import zipfile

try:
    import lief
except ImportError:
    sys.exit("需要先 pip install lief")

DYLIB_NAME = "libh2cheat.dylib"
LOAD_PATH = "@executable_path/Frameworks/" + DYLIB_NAME


def find_main_binary(names):
    # Payload/Foo.app/Foo  —— app 目录名与可执行文件同名，且只有 3 层
    for n in names:
        parts = n.split("/")
        if len(parts) == 3 and parts[0] == "Payload" and parts[1].endswith(".app"):
            if parts[2] == parts[1][:-4]:
                return n
    raise SystemExit("没找到主可执行文件（Payload/*.app/*）")


def patch_binary(src, dst, strip_sig):
    b = lief.parse(src)
    if b is None:
        raise SystemExit("LIEF 解析失败: " + src)
    if str(b.header.cpu_type) not in ("CPU_TYPE.ARM64", "CPU_TYPE.ARM64E"):
        print("[!] 注意：主二进制架构是 %s" % b.header.cpu_type)

    have = [x.name for x in b.libraries]
    if LOAD_PATH in have:
        print("[=] 已经有 LC_LOAD_DYLIB，跳过插入")
    else:
        b.add_library(LOAD_PATH)
        print("[+] 已插入 LC_LOAD_DYLIB %s" % LOAD_PATH)

    if strip_sig:
        try:
            b.remove_signature()
            print("[+] 已剥离原有 code signature")
        except Exception as e:
            print("[!] 剥离签名失败（不影响全能签重签）: %s" % e)

    b.write(dst)

    chk = lief.parse(dst)
    libs = [x.name for x in chk.libraries]
    assert LOAD_PATH in libs, "注入后校验失败"
    print("[+] 校验通过，dylib 列表最后一项 = %s" % libs[-1])
    return chk


def main():
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    ipa_in, dylib, ipa_out = sys.argv[1], sys.argv[2], sys.argv[3]
    strip_sig = "--strip-signature" in sys.argv

    if not os.path.isfile(ipa_in):
        sys.exit("找不到 " + ipa_in)
    if not os.path.isfile(dylib):
        sys.exit("找不到 " + dylib)

    tmp = tempfile.mkdtemp(prefix="h2inject_")
    try:
        with zipfile.ZipFile(ipa_in) as z:
            names = z.namelist()
            main_bin = find_main_binary(names)
            app_dir = os.path.dirname(main_bin)
            print("[*] 主可执行文件: %s" % main_bin)
            raw = os.path.join(tmp, "main.bin")
            with z.open(main_bin) as f, open(raw, "wb") as o:
                shutil.copyfileobj(f, o, 1 << 20)

            patched = os.path.join(tmp, "main.patched")
            patch_binary(raw, patched, strip_sig)
            new_size = os.path.getsize(patched)
            print("[*] 主二进制 %d -> %d 字节" % (os.path.getsize(raw), new_size))

            dylib_entry = app_dir + "/Frameworks/" + DYLIB_NAME

            print("[*] 重打包 IPA（%d 个条目）…" % (len(names) + 1))
            with zipfile.ZipFile(ipa_out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as out:
                for n in names:
                    if n == main_bin:
                        out.write(patched, n)
                    elif n.endswith("/"):
                        out.writestr(n, b"")
                    else:
                        with z.open(n) as f, out.open(n, "w") as o:
                            shutil.copyfileobj(f, o, 1 << 20)
                out.write(dylib, dylib_entry)
                print("[+] 已放入 %s" % dylib_entry)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)

    print("[OK] 输出: %s (%.1f MB)" % (ipa_out, os.path.getsize(ipa_out) / 1048576))


if __name__ == "__main__":
    main()
