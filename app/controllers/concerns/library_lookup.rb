# frozen_string_literal: true

# The Library (Libraries::Library) a request names, for the Library reads
# under /platforms/:id and /companies/:id. The route says which with the
# `library` default (`platform` or `company`). A Company takes `role`:
# `all`, `developed` (default) or `published`; any other answers 422
# `invalid_role`. An unknown id is a 404, and wins over a bad role.
module LibraryLookup
  extend ActiveSupport::Concern

  private

  # The Library, or nil after rendering the 422.
  def requested_library
    return Libraries::Library.platform(GamedbPlatform.find(params[:id])) if params[:library] == "platform"

    company = GamedbCompany.find(params[:id])
    role = requested_role
    return nil if role.nil?

    Libraries::Library.company(company, role: role)
  end

  # The Company role asked for, or nil after rendering the 422.
  def requested_role
    role = params[:role].presence || Libraries::Entries::DEFAULT_ROLE
    return role if role.is_a?(String) && Libraries::Entries::ROLES.key?(role)

    render json: { error: "invalid_role", message: "role must be one of: #{Libraries::Entries::ROLES.keys.join(', ')}" },
      status: :unprocessable_content
    nil
  end
end
