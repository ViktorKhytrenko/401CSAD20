"""Юніт-тести чистої логіки hello_app.core."""

import pytest

from hello_app.core import add, build_greeting


def test_basic_addition():
    """Обов'язковий тест BasicAddition з методички."""
    assert add(2, 3) == 5


@pytest.mark.parametrize(
    ("left", "right", "expected"),
    [(0, 0, 0), (-4, 4, 0), (-7, -8, -15), (10**12, 1, 10**12 + 1)],
)
def test_addition_edge_cases(left, right, expected):
    assert add(left, right) == expected


def test_default_greeting():
    assert build_greeting() == "Hello, World!"


@pytest.mark.parametrize("blank", ["", "   ", None])
def test_blank_name_falls_back_to_world(blank):
    assert build_greeting(blank) == "Hello, World!"


def test_custom_name_is_trimmed():
    assert build_greeting("  Viktor ") == "Hello, Viktor!"
