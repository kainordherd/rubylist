module Email
  class GroupAddressResolver
    def initialize(addresses)
      @addresses = Array(addresses).map { |address| address.to_s.downcase }
    end

    def call
      DiscussionGroup.active.find_by(posting_address: addresses)
    end

    private

    attr_reader :addresses
  end
end
