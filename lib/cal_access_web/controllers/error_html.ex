defmodule CalAccessWeb.ErrorHTML do
  @moduledoc """
  This module is invoked by your endpoint in case of errors on HTML requests.

  See config/config.exs.
  """
  use CalAccessWeb, :html

  # If you want to customize your error pages,
  # uncomment the embed_templates/1 call below
  # and add pages to the error directory:
  #
  #   * lib/cal_access_web/controllers/error_html/404.html.heex
  #   * lib/cal_access_web/controllers/error_html/500.html.heex
  #
  embed_templates "error_html/*"

  # Anything without its own template (403, 422...) stays a plain status
  # line -- never a stack trace or a file path.
  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
