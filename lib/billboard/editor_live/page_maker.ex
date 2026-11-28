defmodule Billboard.EditorLive.PageMaker do
  @moduledoc """
  The editor's form for making a page (`Billboard.Pages.make_page/2`, on a
  site with `new_pages:`), or renaming one the admin made: a panel under
  the bar, opened from the page picker.

  Making one asks for its name, which is what the picker and the admin
  call it, and its address, which follows the name until it's typed
  into itself (`Billboard.Page.NewAddress.from_label/1`). The address
  must be one the site's router sends to its catch-all route
  (`live "/:slug", …`), which only the editor, knowing the router, can
  check. Renaming changes the name alone: the address stays, so links
  to the page keep working.

  `Billboard.EditorLive` holds the form's state (`@page_form`, `nil` while
  it's closed) and handles its events; this builds the state, checks it,
  and draws it.
  """
  use Phoenix.Component

  alias Billboard.Editor.Components
  alias Billboard.Page.NewAddress
  alias Phoenix.LiveView.JS

  @typedoc "The open form: making a page, or renaming `pattern`."
  @type t :: %{
          mode: :make | :rename,
          pattern: String.t() | nil,
          label: String.t(),
          address: String.t(),
          follows?: boolean(),
          errors: %{optional(:label | :address) => String.t()}
        }

  @doc "An empty form for making a page."
  @spec make() :: t()
  def make,
    do: %{mode: :make, pattern: nil, label: "", address: "", follows?: true, errors: %{}}

  @doc "A form for renaming the made page `page`, holding its name."
  @spec rename(Billboard.Directory.Page.t()) :: t()
  def rename(page),
    do: %{
      mode: :rename,
      pattern: page.pattern,
      label: page.label,
      address: page.pattern,
      follows?: false,
      errors: %{}
    }

  @doc """
  The form after a change to its fields (`params`, from the form's
  `"page"`): the address follows the name until the address itself is
  typed into (`_target`), and a fresh change clears the errors of the
  field changed.
  """
  @spec change(t(), map()) :: t()
  def change(%{mode: :rename} = form, params),
    do: %{form | label: params["label"] || form.label, errors: Map.delete(form.errors, :label)}

  def change(form, params) do
    label = params["label"] || form.label
    typed_address? = params["_target"] == ["page", "address"]
    follows? = form.follows? and not typed_address?

    address =
      cond do
        follows? -> NewAddress.from_label(label)
        true -> address(params["address"] || form.address)
      end

    field = if typed_address?, do: :address, else: :label

    %{form | label: label, address: address, follows?: follows?}
    |> Map.put(:errors, Map.delete(form.errors, field))
  end

  # What's typed into the address, as an address: a leading slash, and
  # nothing else changed, so a mistake is shown rather than mended.
  defp address(""), do: ""
  defp address("/" <> _rest = address), do: address
  defp address(address), do: "/" <> address

  @doc """
  The form's problems before it's saved: an empty name, and, when making
  a page, an address that `Billboard.Page.NewAddress` refuses or that
  `router` doesn't send to a catch-all route. `{:ok, form}` when it has
  none.
  """
  @spec check(t(), module()) :: {:ok, t()} | {:error, t()}
  def check(form, router) do
    label = String.trim(form.label)

    errors =
      %{}
      |> put_problem(:label, label == "" && "give the page a name")
      |> put_problem(:address, form.mode == :make && address_problem(form.address, router))

    form = %{form | label: label}
    if errors == %{}, do: {:ok, form}, else: {:error, %{form | errors: errors}}
  end

  defp put_problem(errors, _field, problem) when problem in [nil, false], do: errors
  defp put_problem(errors, field, problem), do: Map.put(errors, field, problem)

  defp address_problem(address, router) do
    NewAddress.problem(address) || route_problem(address, router)
  end

  # The address must reach a route with a parameter, the site's
  # catch-all for made pages. A route of its own, such as `/admin`, is
  # taken, and an address no route matches can't be visited.
  defp route_problem(address, router) do
    case Phoenix.Router.route_info(router, "GET", address, nil) do
      %{route: ^address} ->
        "#{address} is already one of the site's addresses"

      %{route: route} when is_binary(route) ->
        if String.contains?(route, ":"),
          do: nil,
          else: "#{address} is already one of the site's addresses"

      _none ->
        "the site has no route for new pages yet. Ask whoever looks after its code to add one"
    end
  end

  @doc """
  The form with the error the page record gave when it was saved, on
  the field it names, or the name when it names none.
  """
  @spec refused(t(), term()) :: t()
  def refused(form, error) do
    {field, message} = refusal(error)
    %{form | errors: Map.put(form.errors, field, message)}
  end

  defp refusal(%{errors: [first | _]}), do: refusal(first)

  defp refusal(%{field: :pattern, message: "has already been taken"}),
    do: {:address, "there's already a page at that address"}

  defp refusal(%{field: :pattern, message: message}) when is_binary(message),
    do: {:address, message}

  defp refusal(%{field: :label, message: message}) when is_binary(message),
    do: {:label, Billboard.EditorLive.Messages.plain(message)}

  defp refusal(_error), do: {:label, "that didn't save. Try again"}

  defp errors(form, field),
    do:
      form.errors
      |> Map.get(field)
      |> List.wrap()
      |> Enum.map(&Billboard.EditorLive.Messages.sentence/1)

  attr :form, :map, required: true

  @doc "The form's panel, under the bar."
  def panel(assigns) do
    ~H"""
    <section
      id="page-form"
      aria-labelledby="page-form-title"
      class="border-b border-bb-edit-line bg-bb-edit-ground text-bb-edit-ink"
      phx-window-keydown={JS.push("close_page_form")}
      phx-key="Escape"
    >
      <form
        id="page-form-fields"
        phx-change="page_form"
        phx-submit="save_page"
        class="bb-wrap grid gap-4 py-5 md:grid-cols-[1fr_1fr_auto] md:items-end"
      >
        <h2 id="page-form-title" class="bb-edit-type-button md:col-span-3">
          {if @form.mode == :make, do: "New page", else: "Rename this page"}
        </h2>
        <Components.input
          id="page-form-label"
          name="page[label]"
          label="Name"
          value={@form.label}
          hint="What the page is called in the editor, such as ADHD in girls."
          errors={errors(@form, :label)}
          maxlength="60"
          autocomplete="off"
          phx-mounted={JS.focus()}
          phx-debounce="150"
        />
        <Components.input
          :if={@form.mode == :make}
          id="page-form-address"
          name="page[address]"
          label="Address"
          value={@form.address}
          hint="Where it lives on the site. It can't change once it's made."
          errors={errors(@form, :address)}
          maxlength="60"
          autocomplete="off"
          spellcheck="false"
          phx-debounce="150"
        />
        <div :if={@form.mode == :rename} class="grid content-start gap-2">
          <span class="bb-edit-type-label text-bb-edit-soft">Address</span>
          <span id="page-form-address" class="bb-edit-type-body min-h-11 pt-1 text-bb-edit-soft">
            {@form.address}
          </span>
        </div>
        <div class="flex gap-2">
          <Components.button
            id="page-form-cancel"
            type="button"
            variant="secondary"
            phx-click="close_page_form"
          >
            Cancel
          </Components.button>
          <Components.button id="page-form-save" type="submit">
            {if @form.mode == :make, do: "Make page", else: "Rename"}
          </Components.button>
        </div>
      </form>
    </section>
    """
  end
end
