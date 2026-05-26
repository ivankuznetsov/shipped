# frozen_string_literal: true

require "test_helper"
require "shipped"
require "shipped/cli"

module Shipped
  class CLITest < Minitest::Test
    def test_init_dispatches_to_init_command
      fake = Minitest::Mock.new
      fake.expect(:run, 0)

      InitCommand.stub(:new, fake) do
        error = assert_raises(SystemExit) { CLI.new(%w[init]).run }

        assert_equal 0, error.status
      end

      fake.verify
    end

    def test_install_timer_dispatches_to_install_timer_command
      fake = Minitest::Mock.new
      fake.expect(:run, 0)

      InstallTimerCommand.stub(:new, fake) do
        error = assert_raises(SystemExit) { CLI.new(%w[install-timer]).run }

        assert_equal 0, error.status
      end

      fake.verify
    end

    def test_send_dispatches_and_exits_with_return_value
      fake = Minitest::Mock.new
      fake.expect(:run, 7)

      SendCommand.stub(:new, lambda { |dry_run:|
        refute dry_run
        fake
      }) do
        error = assert_raises(SystemExit) { CLI.new(%w[send]).run }

        assert_equal 7, error.status
      end

      fake.verify
    end

    def test_send_dry_run_passes_flag
      fake = Minitest::Mock.new
      fake.expect(:run, 0)

      SendCommand.stub(:new, lambda { |dry_run:|
        assert dry_run
        fake
      }) do
        error = assert_raises(SystemExit) { CLI.new(%w[send --dry-run]).run }

        assert_equal 0, error.status
      end

      fake.verify
    end

    def test_unknown_subcommand_aborts_with_updated_usage
      _stdout, stderr = capture_io do
        assert_raises(SystemExit) { CLI.new(%w[wat]).run }
      end

      assert_includes stderr, "shipped init"
      assert_includes stderr, "shipped install-timer"
      assert_includes stderr, "shipped send"
      refute_includes stderr, "--dry-run"
    end
  end
end
