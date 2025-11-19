import os
user = ["perry", "carlos", "kan", "alice", "josefina", "jaimie", "adalbern", "amayas", "fabienne", "mariya", "cornelius", "harold", "taran", "felix", "angela", "rais", "miriam", "aldo", "timothy", "leilani", "viktor", "linda", "jeanne", "martin", "josef", "roger", "stacy", "suzy", "liz"]
for u in user:
  os.system(f"chage -m 15 {u}")
  os.system(f"chage -M 7 {u}")
