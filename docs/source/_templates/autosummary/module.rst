{{ fullname | escape | underline }}
{% if fullname == "gotm" %}
.. automodule:: gotm

.. rubric:: Classes

.. autosummary::
{% for name in exported %}
   {{ name }}
{%- endfor %}

The lists of stages and hooks are :data:`gotm.component.STAGES` and
:data:`gotm.component.HOOKS`.
{% else %}
.. automodule:: {{ fullname }}
   :members:
   :undoc-members:
   :inherited-members: Component, BaseException, object
   :special-members: __getitem__, __contains__
   :show-inheritance:
   :exclude-members: {{ exported | join(", ") }}
{% for name in exported_in.get(fullname, []) %}
.. autoclass:: gotm.{{ name }}
   :members:
   :undoc-members:
   :inherited-members: Component, BaseException, object
   :special-members: __getitem__, __contains__
   :show-inheritance:
{% endfor %}
{%- endif %}
{% if modules %}
.. rubric:: Modules

.. autosummary::
   :toctree:
   :recursive:
{% for item in modules %}{% if not item.split('.')[-1].startswith('_') %}
   {{ item }}{% endif %}{%- endfor %}
{% endif %}
