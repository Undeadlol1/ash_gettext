defmodule AshGettext.EnumLabelTest do
  use ExUnit.Case, async: true

  alias AshGettextFixture.Crate
  alias AshGettextFixture.Parcel
  alias AshGettextFixture.Shelf

  @ru %{language: "ru"}

  defp parcel(attrs) do
    Parcel
    |> Ash.Changeset.for_create(:create, %{weight: 100})
    |> Ash.Changeset.force_change_attributes(attrs)
    |> Ash.create!()
  end

  test "an actor's language gives the Russian label" do
    parcel = parcel(status: :placed)

    assert Ash.get!(Parcel, parcel.id, load: [:status_label], actor: @ru).status_label ==
             "Заказ размещён"
  end

  test "Ash.load on a record in hand uses the actor's language" do
    parcel = parcel(status: :placed)
    assert Ash.load!(parcel, :status_label, actor: @ru).status_label == "Заказ размещён"
  end

  test "the source language gives the English label" do
    parcel = parcel(status: :shipped)
    assert Ash.get!(Parcel, parcel.id, load: [:status_label]).status_label == "On its way"
  end

  test "a nil attribute gives nil" do
    parcel = parcel([])
    assert Ash.get!(Parcel, parcel.id, load: [:status_label], actor: @ru).status_label == nil
  end

  test "an array attribute gives a list of labels" do
    parcel = parcel(past_statuses: [:placed, :shipped])

    assert Ash.get!(Parcel, parcel.id, load: [:past_statuses_label], actor: @ru).past_statuses_label ==
             ["Заказ размещён", "В пути"]
  end

  test "an existing field with that name is not overwritten" do
    crate = Ash.create!(Crate, %{status: :placed})
    assert Ash.load!(crate, :status_label).status_label == "mine"
  end

  test "an enum that is not an AshGettext.Enum gets no calculation" do
    refute Ash.Resource.Info.calculation(Crate, :kind_label)
  end

  test "an enum with a backend of its own is in the actor's language too" do
    shelf = Ash.create!(Shelf, %{kind: :placed})
    assert Ash.load!(shelf, :kind_label, actor: @ru).kind_label == "Заказ размещён"
  end

  describe "related records, one relationship loaded by Ash in a task" do
    setup do
      shelf = Ash.create!(Shelf, %{})
      Ash.create!(Shelf, %{status: :placed, kind: :placed, parent_id: shelf.id})
      %{shelf: shelf, load: [upper: [:status_label, :kind_label], lower: [:status_label]]}
    end

    test "are in Gettext's current language with no actor", %{shelf: shelf, load: load} do
      Gettext.with_locale("ru", fn ->
        for shelf <- [Ash.load!(shelf, load), Ash.get!(Shelf, shelf.id, load: load)] do
          assert [%{status_label: "Заказ размещён", kind_label: "Заказ размещён"}] = shelf.upper
          assert [%{status_label: "Заказ размещён"}] = shelf.lower
        end
      end)
    end

    test "are in the actor's language, whatever the current one", %{shelf: shelf, load: load} do
      Gettext.with_locale("ru", fn ->
        shelf = Ash.load!(shelf, load, actor: %{language: "en"})
        assert [%{status_label: "Order placed", kind_label: "Order placed"}] = shelf.upper
        assert [%{status_label: "Order placed"}] = shelf.lower
      end)
    end
  end

  test "a query built elsewhere is answered in the language of the process that reads it" do
    shelf = Ash.create!(Shelf, %{status: :placed})
    query = Ash.Query.for_read(Shelf, :read, %{}, load: [:status_label])

    labels =
      Task.await(Task.async(fn -> Gettext.with_locale("ru", fn -> Ash.read!(query) end) end))

    assert Enum.find(labels, &(&1.id == shelf.id)).status_label == "Заказ размещён"
  end
end
