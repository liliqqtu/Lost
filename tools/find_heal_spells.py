import os

spells_dir = r"E:\Dream\资源\FE-Repo-main\FE-Repo-main\Spells n Skills\7. Spells"

keywords = ["heal", "staff", "mend", "recover", "cure", "restor"]

print("Searching for spells in:", spells_dir)
found = []
for root, dirs, files in os.walk(spells_dir):
    for d in dirs:
        lower = d.lower()
        if any(k in lower for k in keywords):
            found.append(os.path.join(root, d))

for p in found:
    print(p)
