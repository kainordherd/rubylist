class AddEmailMessageArchiveSearchIndex < ActiveRecord::Migration[8.0]
  SEARCH_VECTOR = <<~SQL.squish
    to_tsvector(
      'simple',
      coalesce(subject, '') || ' ' ||
      coalesce(from_name, '') || ' ' ||
      coalesce(from_email::text, '') || ' ' ||
      coalesce(body_text, '')
    )
  SQL

  def change
    add_index :email_messages,
      SEARCH_VECTOR,
      using: :gin,
      where: "status IN (0, 4)",
      name: "index_email_messages_on_archive_search"
  end
end
