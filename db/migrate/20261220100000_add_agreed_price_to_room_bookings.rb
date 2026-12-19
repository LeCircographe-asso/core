# frozen_string_literal: true

# What was agreed with the company, as a note for admins: never a payment, never counted as revenue.
class AddAgreedPriceToRoomBookings < ActiveRecord::Migration[8.1]
  def change
    add_column :room_bookings, :agreed_price_cents, :integer
  end
end
