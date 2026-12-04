import base64
import ctypes
import gzip
import os
import re
import shutil
import time
import tkinter as tk
from tkinter import filedialog, messagebox


DEFAULT_SAVE_PATH = os.path.join(
    os.environ.get("LOCALAPPDATA", ""),
    "GeometryDash",
    "CCGameManager.dat",
)

# Geometry Dash GS_value keys
GD_KEYS = {
    "orbs": ("14", "Мана-орбы (синие)"),
    "keys": ("21", "Ключи (Demon Keys)"),
    "diamonds": ("13", "Алмазы"),
    "stars": ("6", "Звёзды"),
    "user_coins": ("12", "Серебряные монеты"),
    "secret_coins": ("8", "Золотые монеты"),
}


def xor_bytes(data: bytes, key: int = 11) -> bytes:
    return bytes(b ^ key for b in data)


def decode_gd_save(path: str) -> str:
    with open(path, "rb") as f:
        raw = f.read()

    xored = xor_bytes(raw, 11).rstrip(b"\x00")
    # Ensure valid base64 padding
    rem = len(xored) % 4
    if rem:
        xored += b"=" * (4 - rem)

    compressed = base64.urlsafe_b64decode(xored)
    xml_bytes = gzip.decompress(compressed)
    return xml_bytes.decode("utf-8", errors="replace")


def encode_gd_save(xml_text: str, path: str) -> None:
    compressed = gzip.compress(xml_text.encode("utf-8"))
    b64 = base64.urlsafe_b64encode(compressed)
    out = xor_bytes(b64, 11)
    with open(path, "wb") as f:
        f.write(out)


def get_gs_block(xml_text: str):
    match = re.search(r"(<k>GS_value</k>\s*<d>)(.*?)(</d>)", xml_text, re.DOTALL)
    return match


def read_gs_stat(gs_inner: str, key_id: str) -> str:
    m = re.search(rf"<k>{re.escape(key_id)}</k>\s*<([si])>([^<]*)</\1>", gs_inner)
    return m.group(2) if m else "0"


def set_gs_stat(gs_inner: str, key_id: str, new_value: str) -> str:
    pattern = rf"(<k>{re.escape(key_id)}</k>\s*<([si])>)([^<]*)(</\2>)"
    if re.search(pattern, gs_inner):
        return re.sub(pattern, rf"\g<1>{new_value}\g<4>", gs_inner, count=1)
    # Key doesn't exist yet -> append inside <d>...</d>
    return gs_inner + f"<k>{key_id}</k><s>{new_value}</s>"


class SasnyGDApp:
    def __init__(self):
        self.root = tk.Tk()
        self.root.title("SASNY GD V1.0")
        self.root.geometry("360x450+25+25")
        self.root.resizable(False, False)
        self.root.configure(bg="#14141c")
        self.root.attributes("-topmost", True)

        self.save_path = DEFAULT_SAVE_PATH
        self.visible = True
        self.f9_was_down = False
        self.entries = {}

        self._build_ui()
        self.load_current_values()

        # Poll F9 globally on Windows (VK_F9 = 0x78)
        self.root.after(80, self._poll_f9)

    def _build_ui(self):
        # Header
        header = tk.Frame(self.root, bg="#1c1c28", pady=10)
        header.pack(fill="x")

        tk.Label(
            header,
            text="SASNY GD V1.0",
            font=("Segoe UI", 16, "bold"),
            fg="#5cff8a",
            bg="#1c1c28",
        ).pack()

        tk.Label(
            header,
            text="Нажми F9 чтобы скрыть / показать окно",
            font=("Segoe UI", 8),
            fg="#9aa0b4",
            bg="#1c1c28",
        ).pack()

        # Warning
        tk.Label(
            self.root,
            text="ВАЖНО: закрой Geometry Dash перед нажатием «Применить»!",
            font=("Segoe UI", 8, "bold"),
            fg="#ffcc55",
            bg="#14141c",
            pady=6,
        ).pack()

        # Fields frame
        form = tk.Frame(self.root, bg="#14141c", padx=18, pady=4)
        form.pack(fill="x")

        for field_key, (_, label_text) in GD_KEYS.items():
            row = tk.Frame(form, bg="#14141c", pady=4)
            row.pack(fill="x")

            tk.Label(
                row,
                text=label_text,
                font=("Segoe UI", 10),
                fg="#e6e8f0",
                bg="#14141c",
                anchor="w",
                width=20,
            ).pack(side="left")

            ent = tk.Entry(
                row,
                font=("Segoe UI", 10, "bold"),
                bg="#222230",
                fg="#5cff8a",
                insertbackground="#5cff8a",
                relief="flat",
                justify="right",
                width=12,
            )
            ent.pack(side="right", ipady=3)
            self.entries[field_key] = ent

        # Buttons
        btns = tk.Frame(self.root, bg="#14141c", padx=18, pady=12)
        btns.pack(fill="x")

        tk.Button(
            btns,
            text="ПРИМЕНИТЬ И СОХРАНИТЬ",
            font=("Segoe UI", 10, "bold"),
            bg="#2e8b57",
            fg="#ffffff",
            activebackground="#3cb371",
            activeforeground="#ffffff",
            relief="flat",
            cursor="hand2",
            pady=8,
            command=self.apply_changes,
        ).pack(fill="x", pady=(0, 6))

        sub_btns = tk.Frame(btns, bg="#14141c")
        sub_btns.pack(fill="x")

        tk.Button(
            sub_btns,
            text="Обновить из сейва",
            font=("Segoe UI", 9),
            bg="#262636",
            fg="#d0d4e4",
            activebackground="#35354a",
            activeforeground="#ffffff",
            relief="flat",
            cursor="hand2",
            pady=5,
            command=self.load_current_values,
        ).pack(side="left", fill="x", expand=True, padx=(0, 4))

        tk.Button(
            sub_btns,
            text="Выбрать файл...",
            font=("Segoe UI", 9),
            bg="#262636",
            fg="#d0d4e4",
            activebackground="#35354a",
            activeforeground="#ffffff",
            relief="flat",
            cursor="hand2",
            pady=5,
            command=self.choose_file,
        ).pack(side="right", fill="x", expand=True, padx=(4, 0))

        # Status bar
        self.status_var = tk.StringVar(value="Готов к работе")
        tk.Label(
            self.root,
            textvariable=self.status_var,
            font=("Segoe UI", 8),
            fg="#8de8a8",
            bg="#101018",
            anchor="w",
            padx=10,
            pady=6,
        ).pack(side="bottom", fill="x")

    def _poll_f9(self):
        try:
            state = ctypes.windll.user32.GetAsyncKeyState(0x78)  # VK_F9
            is_down = bool(state & 0x8000)
            if is_down and not self.f9_was_down:
                self.toggle_window()
            self.f9_was_down = is_down
        except Exception:
            pass
        self.root.after(80, self._poll_f9)

    def toggle_window(self):
        if self.visible:
            self.root.withdraw()
            self.visible = False
        else:
            self.root.deiconify()
            self.root.lift()
            self.root.attributes("-topmost", True)
            self.visible = True

    def choose_file(self):
        chosen = filedialog.askopenfilename(
            title="Выбери CCGameManager.dat",
            filetypes=[("Geometry Dash Save", "*.dat"), ("All files", "*.*")],
        )
        if chosen:
            self.save_path = chosen
            self.load_current_values()

    def load_current_values(self):
        if not os.path.exists(self.save_path):
            self.status_var.set("Файл CCGameManager.dat не найден! Выбери вручную.")
            return

        try:
            xml_text = decode_gd_save(self.save_path)
            gs_match = get_gs_block(xml_text)
            if not gs_match:
                self.status_var.set("Ошибка: не найден блок GS_value в сейве.")
                return

            gs_inner = gs_match.group(2)
            for field_key, (key_id, _) in GD_KEYS.items():
                val = read_gs_stat(gs_inner, key_id)
                ent = self.entries[field_key]
                ent.delete(0, tk.END)
                ent.insert(0, val)

            self.status_var.set("Сейв загружен: " + os.path.basename(self.save_path))
        except Exception as ex:
            self.status_var.set(f"Ошибка чтения: {ex}")

    def apply_changes(self):
        if not os.path.exists(self.save_path):
            messagebox.showerror("SASNY GD", "Файл CCGameManager.dat не найден!")
            return

        new_vals = {}
        for field_key, (_, label_text) in GD_KEYS.items():
            raw = self.entries[field_key].get().strip()
            if not raw.isdigit():
                messagebox.showwarning(
                    "SASNY GD",
                    f"Поле «{label_text}» должно содержать только целое число!",
                )
                return
            new_vals[field_key] = raw

        try:
            # Make automatic backup
            backup_path = f"{self.save_path}.backup_{int(time.time())}"
            shutil.copy2(self.save_path, backup_path)

            xml_text = decode_gd_save(self.save_path)
            gs_match = get_gs_block(xml_text)
            if not gs_match:
                messagebox.showerror("SASNY GD", "Не найден блок GS_value в сохранении.")
                return

            gs_inner = gs_match.group(2)
            for field_key, (key_id, _) in GD_KEYS.items():
                gs_inner = set_gs_stat(gs_inner, key_id, new_vals[field_key])

            updated_xml = (
                xml_text[: gs_match.start(2)]
                + gs_inner
                + xml_text[gs_match.end(2) :]
            )
            encode_gd_save(updated_xml, self.save_path)

            # Also update CCGameManager2.dat so GD 2.2 doesn't roll back to backup save
            save_dir = os.path.dirname(self.save_path)
            save2_path = os.path.join(save_dir, "CCGameManager2.dat")
            if os.path.basename(self.save_path).lower() == "ccgamemanager.dat" and os.path.exists(save2_path):
                shutil.copy2(save2_path, f"{save2_path}.backup_{int(time.time())}")
                encode_gd_save(updated_xml, save2_path)

            # Reload immediately to verify write
            self.load_current_values()
            self.status_var.set("Готово! Сохранено в оба файла + backup.")
            messagebox.showinfo(
                "SASNY GD",
                "Готово! Ресурсы записаны в CCGameManager.dat и CCGameManager2.dat.\n"
                "Теперь запускай Geometry Dash!",
            )
        except Exception as ex:
            messagebox.showerror("SASNY GD", f"Ошибка сохранения:\n{ex}")

    def run(self):
        self.root.mainloop()


if __name__ == "__main__":
    SasnyGDApp().run()
