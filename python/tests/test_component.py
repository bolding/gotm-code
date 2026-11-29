"""The hook machinery (pure Python, no model run)."""

import pytest

from gotm.component import HOOKS, Component, HookTable


class A(Component):
    name = "a"

    def after_meanflow(self, sim):
        pass


class B(Component):
    name = "b"
    after = ("a",)

    def after_meanflow(self, sim):
        pass

    def finish(self, sim):
        pass


def test_only_overridden_hooks_are_called():
    table = HookTable([A()])
    assert [f.__self__.name for f in table.after_meanflow] == ["a"]
    for hook in HOOKS:
        if hook != "after_meanflow":
            assert getattr(table, hook) == ()


def test_after_orders_components():
    table = HookTable([B(), A()])
    assert [f.__self__.name for f in table.after_meanflow] == ["a", "b"]
    assert [f.__self__.name for f in table.finish] == ["b"]


def test_cycle_is_an_error():
    class C(Component):
        name = "c"
        after = ("d",)

    class D(Component):
        name = "d"
        after = ("c",)

    with pytest.raises(ValueError, match="Cycle"):
        HookTable([C(), D()])


def test_duplicate_names_are_an_error():
    with pytest.raises(ValueError, match="Two components"):
        HookTable([A(), A()])


def test_default_name_is_class_name():
    class Unnamed(Component):
        pass

    table = HookTable([Unnamed()])
    assert table["Unnamed"].name == "Unnamed"
