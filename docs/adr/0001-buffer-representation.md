# ADR 0001: Image buffer representation

## Decision

Store each image plane in one row-major Ruby `Array`, wrapped by `JXL::Plane`.
The stride equals the width and no row padding is used.

## Rationale

Flat arrays keep neighbour access simple for Modular prediction and avoid the
pointer chasing of nested arrays. Packed strings save memory but add conversion
cost and obscure integer and floating-point handling.
