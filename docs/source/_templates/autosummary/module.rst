{{ fullname | escape | underline }}

.. automodule:: {{ fullname }}
   :members:
   :undoc-members:
   :inherited-members: Component, BaseException, object
   :special-members: __getitem__, __contains__
   :show-inheritance:
{%- if fullname != "gotm" %}
   :exclude-members: {{ reexported | join(", ") }}
{%- endif %}
{% if modules %}
.. rubric:: Modules

.. autosummary::
   :toctree:
   :recursive:
{% for item in modules %}{% if not item.split('.')[-1].startswith('_') %}
   {{ item }}{% endif %}{%- endfor %}
{% endif %}
