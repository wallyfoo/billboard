defmodule Billboard.Test.Shop.Redirect do
  @moduledoc "The shop's old addresses, forwarding to its pages' new ones, on billboard's default table."
  use Billboard.Redirect, site: Billboard.Test.Shop
end
