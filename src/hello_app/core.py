"""Чиста логіка застосунку: без вводу/виводу, тому її легко покрити юніт-тестами."""

DEFAULT_TARGET = "World"


def add(left: int, right: int) -> int:
    """Повертає суму двох цілих чисел (функція для тесту BasicAddition)."""
    return left + right


def build_greeting(target: str | None = None) -> str:
    """Формує рядок привітання; порожнє або пробільне ім'я замінюється на World."""
    name = (target or "").strip() or DEFAULT_TARGET
    return f"Hello, {name}!"
