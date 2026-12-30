defmodule CalAccess.Ingest.Source do
  @moduledoc """
  Download (with cache) the CalAccess export zip, SHA-256 it, and
  extract the two TSVs the pipeline needs.
  """

  require Logger

  @source_url Application.compile_env!(:cal_access, CalAccess.Ingest)[:source_url]

  @rcpt_basename "RCPT_CD.TSV"
  @cvr_basename "CVR_CAMPAIGN_DISCLOSURE_CD.TSV"

  @doc """
  Returns `%{zip_path: path, sha256: hex, cache_hit?: bool}`.

  `opts` is a map with optional keys `:zip` (use this local path instead
  of downloading), `:refresh` (force a re-download even if cached), and
  `:cache_dir`.
  """
  def fetch(opts) do
    case Map.get(opts, :zip) do
      nil -> fetch_remote(opts)
      path -> fetch_local(path)
    end
  end

  defp fetch_local(path) do
    unless File.exists?(path) do
      raise "zip not found at #{path}"
    end

    %{zip_path: path, sha256: sha256_file(path), cache_hit?: false}
  end

  defp fetch_remote(opts) do
    cache_dir = Map.fetch!(opts, :cache_dir)
    File.mkdir_p!(cache_dir)
    zip_path = Path.join(cache_dir, "dbwebexport.zip")
    refresh? = Map.get(opts, :refresh, false)

    if File.exists?(zip_path) and not refresh? do
      %{zip_path: zip_path, sha256: sha256_file(zip_path), cache_hit?: true}
    else
      download!(@source_url, zip_path)
      %{zip_path: zip_path, sha256: sha256_file(zip_path), cache_hit?: false}
    end
  end

  defp download!(url, zip_path) do
    part = zip_path <> ".part"
    fd = File.open!(part, [:write, :raw, :binary])
    ctr = :counters.new(1, [])
    content_length = :counters.new(1, [])
    last_pct = :counters.new(1, [])

    try do
      resp =
        Req.get!(url,
          decode_body: false,
          retry: false,
          receive_timeout: 60_000,
          into: fn {:data, data}, {req, resp} ->
            :ok = :file.write(fd, data)
            :counters.add(ctr, 1, byte_size(data))

            if :counters.get(content_length, 1) == 0 do
              case Req.Response.get_header(resp, "content-length") do
                [cl] -> :counters.put(content_length, 1, String.to_integer(cl))
                _ -> :ok
              end
            end

            total = :counters.get(content_length, 1)

            if total > 0 do
              pct = trunc(:counters.get(ctr, 1) / total * 100)
              last = :counters.get(last_pct, 1)

              if pct >= last + 5 do
                :counters.put(last_pct, 1, pct)
                Logger.info("calaccess download: #{pct}%")
              end
            end

            {:cont, {req, resp}}
          end
        )

      File.close(fd)

      expected = :counters.get(content_length, 1)
      written = :counters.get(ctr, 1)

      cond do
        resp.status != 200 ->
          File.rm(part)
          raise "download failed: HTTP #{resp.status}"

        expected > 0 and expected != written ->
          File.rm(part)
          raise "download failed: expected #{expected} bytes, wrote #{written}"

        true ->
          File.rename!(part, zip_path)
      end
    rescue
      e ->
        File.close(fd)
        File.rm(part)
        reraise e, __STACKTRACE__
    end
  end

  @doc "SHA-256 of a file on disk, streamed in 2 MB chunks."
  def sha256_file(path) do
    path
    |> File.stream!(2_097_152)
    |> Enum.reduce(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1))
    |> :crypto.hash_final()
    |> Base.encode16(case: :lower)
  end

  @doc """
  Extracts the RCPT and CVR TSVs from the zip into
  `<cache_dir>/extract/<sha256>/`, skipping extraction if both already
  exist at the right size. Returns `%{rcpt: path, cvr: path}`.

  Deletes other `extract/*` directories once a new one is created.
  """
  def extract(zip_path, sha256, cache_dir) do
    {:ok, entries} = :zip.list_dir(to_charlist(zip_path))

    {rcpt_entry, cvr_entry} = pick_entries(entries)

    dir = Path.join([cache_dir, "extract", sha256])
    File.mkdir_p!(dir)

    # :zip.extract preserves each entry's full path (e.g. "CalAccess/DATA/...")
    # under cwd, it does not flatten to the basename.
    rcpt_path = Path.join(dir, to_string(elem(rcpt_entry, 1)))
    cvr_path = Path.join(dir, to_string(elem(cvr_entry, 1)))

    if already_extracted?(rcpt_path, rcpt_entry) and already_extracted?(cvr_path, cvr_entry) do
      %{rcpt: rcpt_path, cvr: cvr_path}
    else
      names = [elem(rcpt_entry, 1), elem(cvr_entry, 1)]

      {:ok, _} =
        :zip.extract(to_charlist(zip_path), [
          {:file_list, names},
          {:cwd, to_charlist(dir)}
        ])

      cleanup_other_extracts(cache_dir, sha256)

      %{rcpt: rcpt_path, cvr: cvr_path}
    end
  end

  defp already_extracted?(path, entry) do
    file_info = elem(entry, 2)
    expected_size = elem(file_info, 1)

    case File.stat(path) do
      {:ok, %{size: ^expected_size}} -> true
      _ -> false
    end
  end

  defp pick_entries(entries) do
    file_entries = Enum.filter(entries, &match?({:zip_file, _, _, _, _, _}, &1))

    rcpt =
      Enum.filter(file_entries, fn {:zip_file, name, _, _, _, _} ->
        Path.basename(to_string(name)) == @rcpt_basename
      end)

    cvr =
      Enum.filter(file_entries, fn {:zip_file, name, _, _, _, _} ->
        Path.basename(to_string(name)) == @cvr_basename
      end)

    case {rcpt, cvr} do
      {[r], [c]} ->
        validate_name!(r)
        validate_name!(c)
        {r, c}

      {[], _} ->
        raise "zip has no #{@rcpt_basename} entry"

      {_, []} ->
        raise "zip has no #{@cvr_basename} entry"

      {r, c} ->
        raise "zip has #{length(r)} #{@rcpt_basename} entries and #{length(c)} " <>
                "#{@cvr_basename} entries; expected exactly one of each"
    end
  end

  defp validate_name!({:zip_file, name, _, _, _, _}) do
    str = to_string(name)

    if String.contains?(str, "..") or String.starts_with?(str, "/") do
      raise "unsafe zip entry name: #{str}"
    end

    :ok
  end

  defp cleanup_other_extracts(cache_dir, keep_sha) do
    extract_root = Path.join(cache_dir, "extract")

    case File.ls(extract_root) do
      {:ok, dirs} ->
        for dir <- dirs, dir != keep_sha do
          File.rm_rf(Path.join(extract_root, dir))
        end

      _ ->
        :ok
    end

    :ok
  end
end
