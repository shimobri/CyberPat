import os
user = ["benjamin", "edarby", "jpearson", "hspecter", "llitt", "dscott", "nnesbitt", "pporter", "kbennett", "mross", "rzane", "dpaulsen", "shuntley", "jpomaville", "sbandaru", "sthomas"]
for u in user:
  os.system(f"chage -m 15 {u}")
  os.system(f"chage -M 7 {u}")
