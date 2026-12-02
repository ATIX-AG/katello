require 'katello_test_helper'

module Katello
  class ContentViewErratumFilterTest < ActiveSupport::TestCase
    def setup
      @repo = katello_repositories(:fedora_17_x86_64)
    end

    TYPICAL_TYPES_RESPONSE =
      " AND \"katello_errata\".\"errata_type\" IN ('bugfix', 'enhancement', 'security')".freeze

    def test_erratum_by_id_returns_arel_for_specified_errata_id
      erratum = katello_errata(:security)
      @repo.errata = [erratum]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :errata_id => erratum.errata_id)
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"errata_id\" IN ('#{erratum.errata_id}')", filter.generate_clauses(@repo).to_sql
    end

    def test_errata_by_start_date_returns_arel_for_errata_by_updated_date_and_errata_type
      start_date = "2017-11-12"
      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :start_date => start_date)
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"updated\" >= '#{start_date}'" + TYPICAL_TYPES_RESPONSE,
        filter.generate_clauses(@repo).to_sql
    end

    def test_errata_by_start_date_returns_arel_for_errata_by_issued_date_and_errata_type
      start_date = "2017-11-12"
      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :start_date => start_date,
                                  :date_type => ContentViewErratumFilterRule::ISSUED)
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"issued\" >= '#{start_date}'" + TYPICAL_TYPES_RESPONSE,
        filter.generate_clauses(@repo).to_sql
    end

    def test_errata_by_end_date_returns_arel_for_errata_by_updated_date_and_errata_type
      end_date = "2020-01-01"
      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :end_date => end_date)
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"updated\" <= '#{end_date}'" + TYPICAL_TYPES_RESPONSE,
        filter.generate_clauses(@repo).to_sql
    end

    def test_errata_by_end_date_returns_arel_for_errata_by_issued_date_and_errata_type
      end_date = "2020-01-01"
      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :end_date => end_date,
                                  :date_type => ContentViewErratumFilterRule::ISSUED)
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"issued\" <= '#{end_date}'" + TYPICAL_TYPES_RESPONSE,
        filter.generate_clauses(@repo).to_sql
    end

    def test_errata_by_type_returns_arel_by_errata_type
      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :types => ['bugfix'])
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"errata_type\" IN ('bugfix')",
        filter.generate_clauses(@repo).to_sql
    end

    def test_errata_by_type_returns_arel_by_errata_type_other
      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :allow_other_types => true)
      id_rule.update!(types: [])
      filter = id_rule.filter
      filter.reload

      assert_equal "\"katello_errata\".\"errata_type\" NOT IN ('security', 'bugfix', 'recommended', 'enhancement', 'optional')",
        filter.generate_clauses(@repo).to_sql
    end

    def test_content_unit_pulp_ids_with_empty_errata_list_returns_empty_result
      rpm1 = @repo.rpms.first
      rpm2 = @repo.rpms.last
      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1")
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2")
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")

      @repo.errata = [erratum1, erratum2]
      @repo.save!

      filter = ContentViewErratumFilter.new

      assert_empty filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_errata_id_returns_errata_package_pulp_hrefs
      rpm1 = @repo.rpms.first
      rpm2 = @repo.rpms.last
      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1")
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2")
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")

      @repo.errata = [erratum1, erratum2]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :errata_id => erratum1.errata_id)
      filter = id_rule.filter
      filter.reload

      assert_equal [rpm1.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_errata_id_does_not_return_protected_errata_content
      rpm1 = @repo.rpms.find_by(pulp_id: 'one-uuid')
      rpm2 = @repo.rpms.find_by(pulp_id: 'two-uuid')
      modular_rpm = @repo.rpms.find_by(pulp_id: 'modular')
      erratum1 = Katello::Erratum.new(pulp_id: "one", errata_id: "ERRATA1")
      erratum1.packages << Katello::ErratumPackage.new(filename: rpm1.filename, name: "e1", nvrea: "e1")
      erratum2 = Katello::Erratum.create(pulp_id: "two", errata_id: "ERRATA2")
      modular_erratum_package = Katello::ErratumPackage.create(filename: modular_rpm.filename, name: "e2", nvrea: "e2", erratum_id: erratum2.id)
      erratum2.packages << Katello::ErratumPackage.new(filename: rpm2.filename, name: "e2-2", nvrea: "e2-2")
      module_stream = ::Katello::ModuleStream.create(name: 'mock', pulp_id: 'mock-module', version: '8050020220115095224', context: 'c5368500', stream: 'av', arch: modular_rpm.arch)
      ::Katello::ModuleStreamErratumPackage.create(module_stream_id: module_stream.id, erratum_package_id: modular_erratum_package.id)

      @repo.module_streams << module_stream
      @repo.errata = [erratum1, erratum2]
      @repo.save!

      filter = FactoryBot.create(:katello_content_view_erratum_filter, inclusion: false)
      FactoryBot.create(:katello_content_view_erratum_filter_rule, errata_id: erratum1.errata_id, content_view_filter_id: filter.id)
      FactoryBot.create(:katello_content_view_erratum_filter_rule, errata_id: erratum2.errata_id, content_view_filter_id: filter.id)
      filter.reload

      assert_equal [modular_rpm.pulp_id, rpm2.pulp_id, module_stream.pulp_id].sort, filter.content_unit_pulp_ids(@repo, [erratum1]).sort
    end

    def test_content_unit_pulp_ids_by_updated_start_date_returns_pulp_hrefs
      rpm1 = @repo.rpms.first
      rpm2 = @repo.rpms.last
      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1", :updated => "2018-01-01",
                                      :errata_type => 'bugfix')
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2", :updated => "2019-06-01",
                                      :errata_type => 'security')
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")

      @repo.errata = [erratum1, erratum2]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :start_date => "2019-01-01")
      filter = id_rule.filter
      filter.reload

      assert_equal [rpm2.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_issued_start_date_returns_pulp_hrefs
      rpm1 = @repo.rpms.first
      rpm2 = @repo.rpms.last
      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1", :issued => "2018-01-01",
                                      :errata_type => 'security')
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2", :issued => "2019-06-01",
                                      :errata_type => 'enhancement')
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")

      @repo.errata = [erratum1, erratum2]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :start_date => "2019-01-01",
                                  :date_type => ContentViewErratumFilterRule::ISSUED)
      filter = id_rule.filter
      filter.reload

      assert_equal [rpm2.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_updated_end_date_returns_pulp_hrefs
      rpm1 = @repo.rpms.first
      rpm2 = @repo.rpms.last
      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1", :updated => "2018-01-01",
                                      :errata_type => 'bugfix')
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2", :updated => "2019-06-01",
                                      :errata_type => 'enhancement')
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")

      @repo.errata = [erratum1, erratum2]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :end_date => "2019-01-01")
      filter = id_rule.filter
      filter.reload
      assert_equal [rpm1.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_issued_end_date_returns_pulp_hrefs
      rpm1 = @repo.rpms.first
      rpm2 = @repo.rpms.last
      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1", :issued => "2018-01-01",
                                      :errata_type => 'enhancement')
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2", :issued => "2019-06-01",
                                      :errata_type => 'enhancement')
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")

      @repo.errata = [erratum1, erratum2]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :start_date => "2019-01-01",
                                  :date_type => ContentViewErratumFilterRule::ISSUED)
      filter = id_rule.filter
      filter.reload

      assert_equal [rpm2.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_errata_type
      rpm1 = @repo.rpms[0]
      rpm2 = @repo.rpms[1]
      rpm3 = @repo.rpms[2]

      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1", :errata_type => 'bugfix')
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2", :errata_type => 'security')
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")
      erratum3 = Katello::Erratum.new(:pulp_id => "three", :errata_id => "ERRATA3", :errata_type => 'not_recognized')
      erratum3.packages << Katello::ErratumPackage.new(:filename => rpm3.filename, :name => "e3", :nvrea => "e3")

      @repo.errata = [erratum2]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :types => ['security'])
      filter = id_rule.filter
      filter.reload

      assert_equal [rpm2.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_errata_type_other
      rpm1 = @repo.rpms[0]
      rpm2 = @repo.rpms[1]
      rpm3 = @repo.rpms[2]

      erratum1 = Katello::Erratum.new(:pulp_id => "one", :errata_id => "ERRATA1", :errata_type => 'bugfix')
      erratum1.packages << Katello::ErratumPackage.new(:filename => rpm1.filename, :name => "e1", :nvrea => "e1")
      erratum2 = Katello::Erratum.new(:pulp_id => "two", :errata_id => "ERRATA2", :errata_type => 'security')
      erratum2.packages << Katello::ErratumPackage.new(:filename => rpm2.filename, :name => "e2", :nvrea => "e2")
      erratum3 = Katello::Erratum.new(:pulp_id => "three", :errata_id => "ERRATA3", :errata_type => 'not_recognized')
      erratum3.packages << Katello::ErratumPackage.new(:filename => rpm3.filename, :name => "e3", :nvrea => "e3")

      @repo.errata = [erratum3]
      @repo.save!

      id_rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :allow_other_types => true)
      id_rule.update!(types: [])
      filter = id_rule.filter
      filter.reload

      assert_equal [rpm3.pulp_id], filter.content_unit_pulp_ids(@repo)
    end

    def test_content_unit_pulp_ids_by_explicit_types_for_inclusion_and_exclusion_filters
      rpms = @repo.rpms.first(3)
      @repo.errata = ['recommended', 'optional', 'feature'].zip(rpms).map do |type, rpm|
        erratum = Erratum.new(:pulp_id => "raw-type-#{type}", :errata_id => "RAW-TYPE-#{type}",
                              :errata_type => type, :updated => '2019-06-01')
        erratum.packages << ErratumPackage.new(:filename => rpm.filename, :name => type, :nvrea => type)
        erratum
      end

      [true, false].each do |inclusion|
        filter = FactoryBot.create(:katello_content_view_erratum_filter, :inclusion => inclusion)
        rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :filter => filter,
                                 :types => ['bugfix'], :start_date => '2019-01-01', :end_date => '2020-01-01')
        assert_empty filter.reload.content_unit_pulp_ids(@repo)

        rule.update!(:types => ['enhancement'])
        assert_empty filter.reload.content_unit_pulp_ids(@repo)

        rule.update!(:types => ['recommended'])
        assert_equal [rpms[0].pulp_id], filter.reload.content_unit_pulp_ids(@repo)

        rule.update!(:types => ['optional'])
        assert_equal [rpms[1].pulp_id], filter.reload.content_unit_pulp_ids(@repo)

        rule.update!(:types => [], :allow_other_types => true)
        assert_equal [rpms[2].pulp_id], filter.reload.content_unit_pulp_ids(@repo)
      end
    end
  end

  class ContentViewErratumFilterTypeMatchingTest < ActiveSupport::TestCase
    def setup
      types = ['security', 'bugfix', 'recommended', 'enhancement', 'optional', 'feature', 'vendor-specific', nil]
      @errata_by_type = types.index_with do |type|
        Erratum.create!(:pulp_id => "saved-type-filter-#{type || 'null'}", :errata_type => type, :updated => '2019-06-01')
      end
      @errata = Erratum.where(:id => @errata_by_type.values.map(&:id))
    end

    def test_bugfix_does_not_include_recommended
      assert_matching_errata_types ['bugfix'], ['bugfix']
    end

    def test_enhancement_does_not_include_optional
      assert_matching_errata_types ['enhancement'], ['enhancement']
    end

    def test_recommended_and_optional_can_be_saved_and_selected_explicitly
      assert_matching_errata_types ['recommended'], ['recommended']
      assert_matching_errata_types ['optional'], ['optional']
    end

    def test_security_only_includes_security
      assert_matching_errata_types ['security'], ['security']
    end

    def test_other_excludes_all_recognized_types
      assert_matching_errata_types ['feature', 'vendor-specific'], [], true
    end

    def test_all_explicit_types_and_other_include_all_non_null_types
      assert_matching_errata_types @errata_by_type.keys.compact, Erratum::TYPES, true
    end

    def test_legacy_all_categories_preserve_existing_results
      assert_matching_errata_types ['security', 'bugfix', 'enhancement', 'feature', 'vendor-specific'],
        ['security', 'bugfix', 'enhancement'], true
    end

    def test_date_only_creation_keeps_legacy_default_types
      rule = FactoryBot.create(:katello_content_view_erratum_filter_rule, :start_date => '2019-01-01')
      assert_equal ['bugfix', 'enhancement', 'security'], rule.reload.types
    end

    def test_subset_does_not_include_unselected_categories
      assert_matching_errata_types ['security', 'bugfix'], ['security', 'bugfix']
      assert_matching_errata_types ['bugfix', 'feature', 'vendor-specific'], ['bugfix'], true
    end

    def test_date_bounds_still_apply_to_explicit_types_and_other
      { 'recommended' => '2018-01-01', 'optional' => '2021-01-01', 'feature' => '2018-01-01' }.each do |type, updated|
        @errata_by_type.fetch(type).update!(:updated => updated)
      end
      assert_matching_errata_types ['security', 'bugfix', 'enhancement', 'vendor-specific'], Erratum::TYPES, true
    end

    def test_empty_types_preserve_date_only_filtering
      assert_matching_errata_types @errata_by_type.keys, []
    end

    private

    def assert_matching_errata_types(expected_types, types, allow_other_types = false)
      rule = FactoryBot.create(:katello_content_view_erratum_filter_rule,
                               :types => types, :allow_other_types => allow_other_types,
                               :start_date => '2019-01-01', :end_date => '2020-01-01')
      rule.update!(:types => types)
      filter = rule.filter.reload

      expected_ids = expected_types.map { |type| @errata_by_type.fetch(type).id }
      assert_equal expected_ids.sort, @errata.where(filter.generate_clauses(nil)).pluck(:id).sort
      assert_equal types, rule.reload.types
    end
  end
end
