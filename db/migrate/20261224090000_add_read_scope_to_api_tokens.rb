# frozen_string_literal: true

# Tokens can now read and manage their posts as well as make them. Existing
# tokens (all "posts:write") get "posts:read" too, so nothing they did stops
# working and the new read endpoints work for them.
class AddReadScopeToApiTokens < ActiveRecord::Migration[8.1]
  def up
    change_column_default :api_tokens, :scopes, from: "posts:write", to: "posts:write posts:read"
    execute "UPDATE api_tokens SET scopes = 'posts:write posts:read' WHERE scopes = 'posts:write'"
  end

  def down
    change_column_default :api_tokens, :scopes, from: "posts:write posts:read", to: "posts:write"
    execute "UPDATE api_tokens SET scopes = 'posts:write' WHERE scopes = 'posts:write posts:read'"
  end
end
