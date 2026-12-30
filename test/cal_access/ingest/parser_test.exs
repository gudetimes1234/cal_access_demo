defmodule CalAccess.Ingest.ParserTest do
  use ExUnit.Case, async: true

  alias CalAccess.Ingest.{Columns, Parser}

  @rcpt_spec Columns.spec(:rcpt)
  @cvr_spec Columns.spec(:cvr)

  defp rcpt_fields(overrides \\ %{}) do
    base = %{
      filing_id: "123",
      amend_id: "0",
      line_item: "1",
      rec_type: "RCPT",
      form_type: "A",
      tran_id: "",
      entity_cd: "",
      ctrib_naml: "Smith",
      ctrib_namf: "Jane"
    }

    base = Map.merge(base, overrides)
    rest = List.duplicate("", 63 - map_size(base))

    [
      base.filing_id,
      base.amend_id,
      base.line_item,
      base.rec_type,
      base.form_type,
      base.tran_id,
      base.entity_cd,
      base.ctrib_naml,
      base.ctrib_namf
      | rest
    ]
  end

  describe "parse_line/4 happy path" do
    test "CRLF line parses into a COPY row with run_id and line_number prefixed" do
      line = Enum.join(rcpt_fields(), "\t") <> "\r\n"

      assert {:ok, iodata} = Parser.parse_line(line, 42, 7, @rcpt_spec)
      row = IO.iodata_to_binary(iodata)
      fields = row |> String.trim_trailing("\n") |> String.split("\t")

      assert Enum.at(fields, 0) == "7"
      assert Enum.at(fields, 1) == "42"
      assert Enum.at(fields, 2) == "123"
      assert String.ends_with?(row, "\n")
    end

    test "bare LF (no CR) line also parses" do
      line = Enum.join(rcpt_fields(), "\t") <> "\n"
      assert {:ok, _iodata} = Parser.parse_line(line, 1, 1, @rcpt_spec)
    end
  end

  describe "field-count mismatch" do
    test "too few fields is rejected with a clear reason" do
      line = "123\t0\t1\tRCPT\r\n"
      assert {:reject, {10, nil, reason}} = Parser.parse_line(line, 10, 1, @rcpt_spec)
      assert reason =~ "expected 63 tab-separated fields, found 4"
    end

    test "a bare-LF short line names the line-break cause" do
      line = "123\t0\t1\tRCPT\n"
      assert {:reject, {10, nil, reason}} = Parser.parse_line(line, 10, 1, @rcpt_spec)
      assert reason =~ "line ends without CR"
      assert reason =~ "line break"
    end

    test "CVR field-count mismatch names FILING_ID/AMEND_ID when they're numeric" do
      line = "938099\t0\tCVR\r\n"
      assert {:reject, {5, nil, reason}} = Parser.parse_line(line, 5, 1, @cvr_spec)
      assert reason =~ "FILING_ID 938099, AMEND_ID 0"
    end
  end

  describe "backslash and CR escaping for COPY" do
    test "a field with a backslash is doubled" do
      line = Enum.join(rcpt_fields(%{ctrib_naml: "O\\Brien"}), "\t") <> "\r\n"
      assert {:ok, iodata} = Parser.parse_line(line, 1, 1, @rcpt_spec)
      row = IO.iodata_to_binary(iodata)
      assert row =~ "O\\\\Brien"
    end

    test "a field with an embedded CR is escaped, not left raw" do
      line = Enum.join(rcpt_fields(%{ctrib_naml: "Line1\rLine2"}), "\t") <> "\r\n"
      assert {:ok, iodata} = Parser.parse_line(line, 1, 1, @rcpt_spec)
      row = IO.iodata_to_binary(iodata)
      assert row =~ "Line1\\rLine2"
      refute row =~ "Line1\rLine2"
    end

    test "copy_field/1 turns an empty field into \\N" do
      assert Parser.copy_field("") == "\\N"
    end

    test "copy_field/1 passes a plain field through unchanged" do
      assert Parser.copy_field("plain") == "plain"
    end
  end

  describe "privacy columns" do
    test "CVR privacy columns are dropped from the COPY row" do
      fields =
        Columns.cvr_header()
        |> Enum.with_index()
        |> Enum.map(fn {name, i} ->
          cond do
            name == "FILING_ID" -> "999"
            name == "AMEND_ID" -> "0"
            name == "FILER_PHON" -> "555-1212-SECRET"
            true -> "v#{i}"
          end
        end)

      line = Enum.join(fields, "\t") <> "\r\n"
      assert {:ok, iodata} = Parser.parse_line(line, 1, 1, @cvr_spec)
      row = IO.iodata_to_binary(iodata)

      refute row =~ "SECRET"
      # run_id + line_number + 77 staged columns (86 - 9 privacy)
      assert row |> String.trim_trailing("\n") |> String.split("\t") |> length() == 79
    end
  end

  describe "embedded NUL bytes" do
    test "a field with a NUL byte is rejected, since Postgres text columns can't store one" do
      line = Enum.join(rcpt_fields(%{ctrib_naml: "NAVARRO\0POWERS"}), "\t") <> "\r\n"
      assert {:reject, {1, nil, reason}} = Parser.parse_line(line, 1, 1, @rcpt_spec)
      assert reason =~ "NUL byte"
    end
  end

  describe "key checks" do
    test "non-digit FILING_ID is rejected" do
      line = Enum.join(rcpt_fields(%{filing_id: "abc"}), "\t") <> "\r\n"
      assert {:reject, {1, "FILING_ID", _reason}} = Parser.parse_line(line, 1, 1, @rcpt_spec)
    end

    test "non-digit AMEND_ID is rejected" do
      line = Enum.join(rcpt_fields(%{amend_id: "x"}), "\t") <> "\r\n"
      assert {:reject, {1, "AMEND_ID", _reason}} = Parser.parse_line(line, 1, 1, @rcpt_spec)
    end

    test "blank LINE_ITEM on RCPT is rejected" do
      line = Enum.join(rcpt_fields(%{line_item: ""}), "\t") <> "\r\n"
      assert {:reject, {1, "LINE_ITEM", _reason}} = Parser.parse_line(line, 1, 1, @rcpt_spec)
    end
  end

  describe "process_chunk/3" do
    test "splits a chunk into staged rows and rejects" do
      good = Enum.join(rcpt_fields(), "\t") <> "\r\n"
      bad = "123\t0\t1\tRCPT\r\n"

      {iodata, staged, rejects} =
        Parser.process_chunk([{good, 1}, {bad, 2}], 1, @rcpt_spec)

      assert staged == 1
      assert length(iodata) == 1
      assert [{2, nil, _reason}] = rejects
    end
  end
end
