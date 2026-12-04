# 3D-модели в проекте

Встроенная мебель в `assets/models/*.glb` — из бесплатного набора **Home Interior**
автора **Quaternius** (https://quaternius.com).

- Лицензия: **CC0 1.0 Universal** (public domain, можно использовать в коммерческих играх).
- Источник: https://github.com/bstrauss23/quaternius-models (`home-interior/`).
- Формат: glTF 2.0 (`.glb`), ~1 unit = 1 метр, начало координат — на полу.

Файлы крошечные (4–30 КБ каждый), потому что это low-poly геометрия с материалами
без текстур — она идеально ложится в стилизованный стиль игры и не раздувает сборку.

Хотите заменить мебель на свою — просто положите `.glb` в папку `models/` рядом с
`VPUSTIT_ILI_NET.exe` (см. `models_template/README.txt`).
