require "test_helper"

module MaxPage
  class PushNotifierTest < ActiveSupport::TestCase
    setup do
      PushSubscription.delete_all
      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
      end
      @ok = PushSubscription.register!(endpoint: "https://push.example/ok", p256dh: "k", auth: "a")
      @gone = PushSubscription.register!(endpoint: "https://push.example/gone", p256dh: "k", auth: "a")
      @broken = PushSubscription.register!(endpoint: "https://push.example/broken", p256dh: "k", auth: "a")
    end

    teardown { MaxPage.setup { } }

    def with_web_push(fake)
      original = WebPush.method(:payload_send)
      WebPush.define_singleton_method(:payload_send, &fake)
      yield
    ensure
      WebPush.define_singleton_method(:payload_send, original)
    end

    test "sends to every device, removes expired ones and counts failures" do
      sent = []
      fake = lambda do |**args|
        case args[:endpoint]
        when /gone/ then raise WebPush::ExpiredSubscription.new(Struct.new(:code, :body, :inspect).new("410", "", ""), "push.example")
        when /broken/ then raise StandardError, "boom"
        else sent << args
        end
      end

      result = nil
      with_web_push(fake) { result = PushNotifier.deliver({ title: "Hi", body: "There" }) }

      assert_equal [1, 1, 1], [result.sent, result.removed, result.failed]
      assert_nil PushSubscription.find_by(endpoint: @gone.endpoint)
      assert_equal "https://push.example/ok", sent.first[:endpoint]
      assert_equal "Hi", JSON.parse(sent.first[:message])["title"]
      assert_equal "mailto:ops@example.com", sent.first[:vapid][:subject]
    end

    test "notify_failures summarises the failing metrics" do
      metric = Metric.new.tap { |m| m.name = "Users"; m.verify = true; m.block = -> { false } }
      captured = nil
      with_web_push(->(**args) { captured = JSON.parse(args[:message]) }) do
        PushNotifier.notify_failures([metric])
      end

      assert_equal "Something is wrong!", captured["title"]
      assert_includes captured["body"], "Users"
    end

    test "notify_failures does nothing without failures" do
      assert_nil PushNotifier.notify_failures([])
    end

    test "refuses to send when push is not configured" do
      MaxPage.setup { }
      assert_raises(ArgumentError) { PushNotifier.deliver({ title: "x" }) }
    end
  end
end
