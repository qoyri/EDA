defmodule EDA.Test.DaveGateway.Build do
  @moduledoc false

  # Has the test gateway's library built again when it is missing.
  #
  # The library is a build product: git ignores it, and a `_build` kept from an earlier run, as
  # a CI cache does, holds EDA.Test.DaveGateway.Native compiled but not the library it loads.
  # Mix then keeps the module as it is, the crate is never built, and every group test fails on
  # a NIF that is not there. The native module cannot ask for its own recompilation: Mix asks a
  # module it can load, and that one does not load without its library. This module loads, asks,
  # and the native module, which calls it while compiling, is compiled again with it.

  @doc false
  def __mix_recompile__?, do: Path.wildcard(library()) == []

  @doc "Where the library is once built, whatever its extension on the platform."
  @spec library() :: String.t()
  def library do
    Path.join([Mix.Project.app_path(), "priv", "native", "eda_dave_test_gateway.*"])
  end
end
