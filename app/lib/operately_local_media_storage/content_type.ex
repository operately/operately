defmodule OperatelyLocalMediaStorage.ContentType do
  @moduledoc """
  Conservative byte identification for local inline media, independent of upload metadata.

  Reads at most 4 KiB of headers plus fixed-size container headers and trailers.
  This identifies formats, not codec validity: unsupported layouts fail closed to a
  download. Never use this to decide whether arbitrary content is safe without an
  explicit Content-Type, nosniff, and the serving plug's disposition policy.
  """

  @header_limit 4096
  @mp4_brands ["isom", "iso2", "iso3", "iso4", "iso5", "iso6", "mp41", "mp42", "avc1", "M4V "]

  def identify(path) do
    File.open!(path, [:read, :binary], fn file ->
      {:ok, size} = :file.position(file, :eof)
      header = read(file, 0, min(size, @header_limit))
      trailer = read(file, max(0, size - 12), min(size, 12))
      identify(header, trailer, size, file)
    end)
  end

  defp identify(<<137, "PNG\r\n", 26, 10, 13::32, "IHDR", width::32, height::32, depth, color, 0, 0, interlace, crc::32, _::binary>>, trailer, size, file)
       when width > 0 and height > 0 and interlace in [0, 1] and size >= 57 do
    ihdr = <<"IHDR", width::32, height::32, depth, color, 0, 0, interlace>>

    valid_depth =
      case color do
        0 -> depth in [1, 2, 4, 8, 16]
        3 -> depth in [1, 2, 4, 8]
        value when value in [2, 4, 6] -> depth in [8, 16]
        _ -> false
      end

    if valid_depth and :erlang.crc32(ihdr) == crc and trailer == <<0::32, "IEND", 174, 66, 96, 130>> and png_chunks?(file, 33, size, 128, false), do: "image/png"
  end

  defp identify(<<255, 216, rest::binary>>, trailer, _size, _file) do
    if String.ends_with?(trailer, <<255, 217>>) and jpeg_frame?(rest, false), do: "image/jpeg"
  end

  defp identify(<<signature::binary-size(6), width::little-16, height::little-16, packed, _background, _aspect, rest::binary>>, trailer, _size, _file)
       when signature in ["GIF87a", "GIF89a"] and width > 0 and height > 0 and byte_size(rest) > 0 do
    table_size = if Bitwise.band(packed, 0x80) != 0, do: 3 * Bitwise.bsl(1, Bitwise.band(packed, 7) + 1), else: 0

    if byte_size(rest) > table_size do
      <<_table::binary-size(table_size), blocks::binary>> = rest
      if String.ends_with?(trailer, <<59>>) and gif_image?(blocks), do: "image/gif"
    end
  end

  defp identify(<<"RIFF", riff_size::little-32, "WEBP", kind::binary-size(4), chunk_size::little-32, payload::binary>>, _trailer, size, file)
       when riff_size + 8 == size and chunk_size > 0 and chunk_size + 20 <= size do
    if webp_frame?(kind, payload, chunk_size) or (kind == "VP8X" and chunk_size == 10 and webp_chunks?(file, 30, size, 64)), do: "image/webp"
  end

  defp identify(<<box_size::32, "ftyp", _::binary>> = header, _trailer, size, file)
       when box_size >= 16 and rem(box_size, 4) == 0 and box_size <= byte_size(header) and box_size < size do
    <<_::binary-size(8), major::binary-size(4), _minor::32, compatible::binary-size(box_size - 16), _::binary>> = header
    brands = [major | for(<<brand::binary-size(4) <- compatible>>, do: brand)]
    avif = "avif" in brands or "avis" in brands
    mp4 = Enum.any?(brands, &(&1 in @mp4_brands))
    boxes = boxes(file, box_size, size, 64, [])

    cond do
      avif and not mp4 and "meta" in boxes and "mdat" in boxes -> "image/avif"
      mp4 and not avif and "moov" in boxes and "mdat" in boxes -> "video/mp4"
      true -> nil
    end
  end

  defp identify(<<0x1A, 0x45, 0xDF, 0xA3, rest::binary>> = prefix, _trailer, size, _file) do
    with {:ok, length, rest} <- vint(rest),
         true <- length <= byte_size(rest),
         <<header::binary-size(length), 0x18, 0x53, 0x80, 0x67, segment::binary>> <- rest,
         ["webm"] <- ebml_doc_types(header, []),
         {:ok, segment_size, payload} <- vint(segment),
         # Live/unknown-length segments are deliberately downloaded.
         true <- segment_size > 0 and segment_size == size - (byte_size(prefix) - byte_size(payload)) do
      "video/webm"
    else
      _ -> nil
    end
  end

  defp identify(_, _, _, _), do: nil

  defp png_chunks?(file, offset, size, budget, has_data) when budget > 0 and offset + 12 <= size do
    case read(file, offset, 8) do
      <<0::32, "IEND">> ->
        has_data and offset + 12 == size

      <<length::32, type::binary-size(4)>> when offset + length + 12 < size and type != "IHDR" ->
        png_chunks?(file, offset + length + 12, size, budget - 1, has_data or (type == "IDAT" and length > 0))

      _ ->
        false
    end
  end

  defp png_chunks?(_, _, _, _, _), do: false

  defp jpeg_frame?(<<255, marker, length::16, rest::binary>>, has_frame) when length >= 2 and byte_size(rest) >= length - 2 do
    <<payload::binary-size(length - 2), remaining::binary>> = rest

    cond do
      marker in [0xC0, 0xC1, 0xC2] ->
        case payload do
          <<8, height::16, width::16, components, channels::binary>> when height > 0 and width > 0 and components in [1, 3, 4] and byte_size(channels) == components * 3 -> jpeg_frame?(remaining, true)
          _ -> false
        end

      marker in 0xE0..0xEF or marker in [0xDB, 0xC4, 0xFE, 0xDD] ->
        jpeg_frame?(remaining, has_frame)

      marker == 0xDA ->
        has_frame and byte_size(payload) >= 6 and byte_size(remaining) > 2

      true ->
        false
    end
  end

  defp jpeg_frame?(_, _), do: false

  defp webp_frame?("VP8 ", <<_::24, 0x9D, 0x01, 0x2A, width::little-16, height::little-16, _::binary>>, length),
    do: length >= 10 and Bitwise.band(width, 0x3FFF) > 0 and Bitwise.band(height, 0x3FFF) > 0

  defp webp_frame?("VP8L", <<0x2F, _::32, _::binary>>, length), do: length >= 5
  defp webp_frame?(_, _, _), do: false

  defp webp_chunks?(file, offset, size, budget) when budget > 0 and offset + 8 < size do
    case read(file, offset, min(64, size - offset)) do
      <<type::binary-size(4), length::little-32, payload::binary>> when length > 0 and offset + 8 + length <= size ->
        cond do
          webp_frame?(type, payload, length) ->
            true

          type == "ANMF" and length > 24 ->
            case payload do
              <<_frame_header::binary-size(16), kind::binary-size(4), frame_size::little-32, frame::binary>> -> webp_frame?(kind, frame, frame_size)
              _ -> false
            end

          true ->
            webp_chunks?(file, offset + 8 + length + rem(length, 2), size, budget - 1)
        end

      _ ->
        false
    end
  end

  defp webp_chunks?(_, _, _, _), do: false

  defp gif_image?(<<0x21, _label, blocks::binary>>) do
    case gif_extension(blocks) do
      {:ok, rest} -> gif_image?(rest)
      :error -> false
    end
  end

  defp gif_image?(<<0x2C, _left::16, _top::16, width::little-16, height::little-16, packed, rest::binary>>) when width > 0 and height > 0 do
    table_size = if Bitwise.band(packed, 0x80) != 0, do: 3 * Bitwise.bsl(1, Bitwise.band(packed, 7) + 1), else: 0

    case rest do
      <<_table::binary-size(table_size), code_size, block_size, payload::binary>> -> code_size in 2..8 and block_size > 0 and byte_size(payload) >= block_size
      _ -> false
    end
  end

  defp gif_image?(_), do: false

  defp gif_extension(<<0, rest::binary>>), do: {:ok, rest}

  defp gif_extension(<<length, rest::binary>>) when length <= byte_size(rest) do
    <<_block::binary-size(length), rest::binary>> = rest
    gif_extension(rest)
  end

  defp gif_extension(_), do: :error

  # Walk only bounded top-level box headers, seeking past potentially large payloads.
  # Reject incomplete, extended-size, zero-size, or overly complex containers.
  defp boxes(_file, size, size, _budget, types), do: types

  defp boxes(file, offset, size, budget, types) when budget > 0 and offset + 8 <= size do
    case read(file, offset, 8) do
      <<length::32, type::binary-size(4)>> when length >= 8 and offset + length <= size -> boxes(file, offset + length, size, budget - 1, if(length > 8, do: [type | types], else: types))
      _ -> []
    end
  end

  defp boxes(_, _, _, _, _), do: []

  # EBML header elements have two-byte IDs; only an exact DocType value admits WebM.
  defp ebml_doc_types(<<>>, types), do: types

  defp ebml_doc_types(<<id::16, rest::binary>>, types) do
    with {:ok, length, rest} <- vint(rest),
         true <- length <= byte_size(rest) do
      <<value::binary-size(length), rest::binary>> = rest
      ebml_doc_types(rest, if(id == 0x4282, do: [value | types], else: types))
    else
      _ -> []
    end
  end

  defp ebml_doc_types(_, _), do: []

  defp vint(<<first, _::binary>> = bytes) when first > 0 do
    length = Enum.find(1..8, fn length -> Bitwise.band(first, Bitwise.bsl(1, 8 - length)) != 0 end)

    if byte_size(bytes) >= length do
      <<encoded::unsigned-big-integer-size(length * 8), rest::binary>> = bytes
      {:ok, Bitwise.band(encoded, Bitwise.bsl(1, 7 * length) - 1), rest}
    else
      :error
    end
  end

  defp vint(_), do: :error

  defp read(_file, _offset, 0), do: <<>>

  defp read(file, offset, length) do
    case :file.pread(file, offset, length) do
      {:ok, bytes} -> bytes
      _ -> <<>>
    end
  end
end
