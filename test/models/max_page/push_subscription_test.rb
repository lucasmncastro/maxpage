require "test_helper"

module MaxPage
  class PushSubscriptionTest < ActiveSupport::TestCase
    test "register! creates a subscription" do
      assert_difference -> { PushSubscription.count }, 1 do
        PushSubscription.register!(endpoint: "https://push.example/1", p256dh: "k", auth: "a")
      end
    end

    test "register! updates the keys of an already known device" do
      PushSubscription.register!(endpoint: "https://push.example/1", p256dh: "k", auth: "a")

      assert_no_difference -> { PushSubscription.count } do
        PushSubscription.register!(endpoint: "https://push.example/1", p256dh: "k2", auth: "a2")
      end
      assert_equal "k2", PushSubscription.find_by!(endpoint: "https://push.example/1").p256dh
    end

    test "requires endpoint and keys" do
      assert_not PushSubscription.new.valid?
    end
  end
end
