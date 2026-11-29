defmodule AshGettext.InterpolatedMessageExtractTest do
  # Runs Gettext's own extractor, which is global state, so not async.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag :tmp_dir

  @app """
  defmodule NS.Gettext do
    use Gettext.Backend, otp_app: :ash_gettext, priv: "PRIV"
  end

  defmodule NS.Grant do
    use Ash.Resource.Change

    @impl true
    def change(changeset, _opts, _context) do
      Ash.Changeset.add_error(changeset, field: :weight, message: "Grant failed: \#{inspect(changeset)}")
    end
  end

  defmodule NS.Heavy do
    use Ash.Resource.Change

    @impl true
    def change(changeset, _opts, _context) do
      case Ash.Changeset.get_attribute(changeset, :weight) do
        weight when weight > 900 ->
          Ash.Changeset.add_error(changeset, field: :weight, message: "too heavy: \#{weight}")

        _fine ->
          Ash.Changeset.add_error(changeset, field: :weight, message: "must be a weight")
      end
    end
  end

  defmodule NS.Parcel do
    use Ash.Resource,
      domain: NS.Shop,
      data_layer: Ash.DataLayer.Ets,
      extensions: [AshGettext.Resource]

    actions do
      defaults([:read])

      create :create do
        change({NS.Grant, []})
        change({NS.Heavy, []})
      end
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:weight, :integer, public?: true)
    end
  end

  defmodule NS.Shop do
    use Ash.Domain, extensions: [AshGettext.Domain], validate_config_inclusion?: false

    gettext do
      backend(NS.Gettext)
      locale_resolver(AshGettextFixture.ActorLanguage)
    end

    resources do
      resource(NS.Parcel)
    end
  end
  """

  @constant_only """
  defmodule NS.Gettext do
    use Gettext.Backend, otp_app: :ash_gettext, priv: "PRIV"
  end

  defmodule NS.Heavy do
    use Ash.Resource.Change

    @impl true
    def change(changeset, _opts, _context) do
      Ash.Changeset.add_error(changeset, field: :weight, message: "too heavy")
    end
  end

  defmodule NS.Parcel do
    use Ash.Resource,
      domain: NS.Shop,
      data_layer: Ash.DataLayer.Ets,
      extensions: [AshGettext.Resource]

    actions do
      defaults([:read])

      create :create do
        change({NS.Heavy, []})
      end
    end

    attributes do
      uuid_primary_key(:id)
      attribute(:weight, :integer, public?: true)
    end
  end

  defmodule NS.Shop do
    use Ash.Domain, extensions: [AshGettext.Domain], validate_config_inclusion?: false

    gettext do
      backend(NS.Gettext)
      locale_resolver(AshGettextFixture.ActorLanguage)
    end

    resources do
      resource(NS.Parcel)
    end
  end
  """

  defp write_app(tmp_dir, namespace, template) do
    path = Path.join(tmp_dir, "app.ex")
    priv = Path.join(tmp_dir, "priv")

    source =
      template
      |> String.replace("NS", namespace)
      |> String.replace("PRIV", priv)

    File.mkdir_p!(priv)
    File.write!(path, source)
    {Path.relative_to_cwd(path), source}
  end

  defp line_of(source, snippet),
    do: Enum.find_index(String.split(source, "\n"), &(&1 =~ snippet)) + 1

  defp extract(path) do
    Gettext.Extractor.enable()

    try do
      capture_io(:stderr, fn -> Code.compile_file(path) end)
    after
      Gettext.Extractor.disable()
    end
  end

  test "an interpolated message in a change a resource uses fails extraction", %{
    tmp_dir: tmp_dir
  } do
    {path, source} = write_app(tmp_dir, "InterpolatedOne", @app)

    error = assert_raise CompileError, fn -> extract(path) end

    assert error.description =~ "#{path}:#{line_of(source, "too heavy")}"
  end

  test "every interpolated message is named in the one error", %{tmp_dir: tmp_dir} do
    {path, source} = write_app(tmp_dir, "InterpolatedTwo", @app)

    error = assert_raise CompileError, fn -> extract(path) end

    assert error.description =~ "#{path}:#{line_of(source, "Grant failed")}"
    assert error.description =~ "#{path}:#{line_of(source, "too heavy")}"
  end

  test "constant messages still extract", %{tmp_dir: tmp_dir} do
    {path, _source} = write_app(tmp_dir, "ConstantOnly", @constant_only)

    extract(path)

    msgids =
      for {_path, {_, contents}} <- Gettext.Extractor.pot_files(:ash_gettext, []),
          {:ok, po} = contents |> IO.iodata_to_binary() |> Expo.PO.parse_string(),
          message <- po.messages,
          do: IO.iodata_to_binary(message.msgid)

    assert "too heavy" in msgids
  end

  test "a normal compile raises nothing", %{tmp_dir: tmp_dir} do
    {path, _source} = write_app(tmp_dir, "NotExtracting", @app)

    capture_io(:stderr, fn -> Code.compile_file(path) end)

    assert Code.ensure_loaded?(NotExtracting.Parcel)
  end
end
