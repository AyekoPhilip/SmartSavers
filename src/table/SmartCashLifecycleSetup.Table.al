table 50800 "Smart Cash Lifecycle Setup"
{
    Caption = 'Smart Cash Lifecycle Setup';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key';
        }
        // Posting
        field(10; "Posting Template User ID"; Code[50])
        {
            Caption = 'Posting Template User ID';
            ToolTip = 'Specifies the user whose Automated Posting banking template supplies the Bills journal batch for scheduled and catch-up runs. Use a dedicated service account.';
            TableRelation = "Banking User Template"."Account ID" where("Account Type" = const("Automated Posting"));
            ValidateTableRelation = false;
        }
        field(11; "Default Penalty %"; Decimal)
        {
            Caption = 'Default Penalty %';
            ToolTip = 'Specifies the penalty percentage charged on the outstanding balance when a Smart Cash loan defaults.';
            InitValue = 20;
            MinValue = 0;
            DecimalPlaces = 0 : 2;
        }
        field(13; "Rollover Interest %"; Decimal)
        {
            Caption = 'Rollover Interest %';
            ToolTip = 'Specifies the interest charged at rollover (day 30), as a percentage of the outstanding principal. For example, 7% of 20,000 = 1,400.';
            InitValue = 7;
            MinValue = 0;
            DecimalPlaces = 0 : 2;
        }
        field(12; "Post Lifecycle Journal"; Boolean)
        {
            Caption = 'Post Lifecycle Journal';
            ToolTip = 'Specifies whether unattended runs post the lifecycle journal. When off, the journal is left in the Bills batch for review.';
            InitValue = true;
        }
        // Schedule
        field(20; "Lifecycle Start Time"; Time)
        {
            Caption = 'Lifecycle Start Time';
            ToolTip = 'Specifies the time of day the lifecycle job runs. A catch-up does not run the lifecycle before this time.';
        }
        field(21; "Reminder Start Time"; Time)
        {
            Caption = 'Reminder Start Time';
            ToolTip = 'Specifies the time of day rollover reminder SMS are sent. A catch-up does not send reminders before this time.';
        }
        // Catch-up
        field(30; "Catch-up on Login"; Boolean)
        {
            Caption = 'Catch-up on Login';
            ToolTip = 'Specifies whether a staff login starts today''s missed run in the background.';
        }
        field(31; "Catch-up on List Open"; Boolean)
        {
            Caption = 'Catch-up on Smart Cash List Open';
            ToolTip = 'Specifies whether opening the Smart Cash Loans list starts today''s missed run in the background.';
        }
        field(32; "Catch-up Retry Minutes"; Integer)
        {
            Caption = 'Catch-up Retry Minutes';
            ToolTip = 'Specifies how long to wait before another catch-up may be started after one was started or failed.';
            InitValue = 60;
            MinValue = 5;
        }
        // Run status (maintained by the system)
        field(40; "Last Lifecycle Run Date"; Date)
        {
            Caption = 'Last Lifecycle Run Date';
            Editable = false;
        }
        field(41; "Last Lifecycle Run At"; DateTime)
        {
            Caption = 'Last Lifecycle Run At';
            Editable = false;
        }
        field(42; "Last Lifecycle Run By"; Code[50])
        {
            Caption = 'Last Lifecycle Run By';
            Editable = false;
        }
        field(43; "Lifecycle Running Since"; DateTime)
        {
            Caption = 'Lifecycle Running Since';
            Editable = false;
        }
        field(45; "Last Reminder Run Date"; Date)
        {
            Caption = 'Last Reminder Run Date';
            Editable = false;
        }
        field(46; "Last Reminder Run At"; DateTime)
        {
            Caption = 'Last Reminder Run At';
            Editable = false;
        }
        field(47; "Last Reminder Run By"; Code[50])
        {
            Caption = 'Last Reminder Run By';
            Editable = false;
        }
        field(48; "Reminder Running Since"; DateTime)
        {
            Caption = 'Reminder Running Since';
            Editable = false;
        }
        field(50; "Last Catch-up Started At"; DateTime)
        {
            Caption = 'Last Catch-up Started At';
            Editable = false;
        }
        field(51; "Last Catch-up Started By"; Code[50])
        {
            Caption = 'Last Catch-up Started By';
            Editable = false;
        }
        field(52; "Last Catch-up Trigger"; Text[30])
        {
            Caption = 'Last Catch-up Trigger';
            Editable = false;
        }
        field(53; "Last Catch-up Error"; Text[250])
        {
            Caption = 'Last Catch-up Error';
            Editable = false;
        }
        field(54; "Last Catch-up Error At"; DateTime)
        {
            Caption = 'Last Catch-up Error At';
            Editable = false;
        }
        field(60; "Lifecycle Job Queue Entry ID"; Guid)
        {
            Caption = 'Lifecycle Job Queue Entry ID';
            Editable = false;
        }
        field(61; "Reminder Job Queue Entry ID"; Guid)
        {
            Caption = 'Reminder Job Queue Entry ID';
            Editable = false;
        }
        // Loan offer SMS (members without a running Smart Cash loan who qualify for one)
        field(70; "Send Loan Offer SMS"; Boolean)
        {
            Caption = 'Send Loan Offer SMS';
            ToolTip = 'Specifies whether members who have no running Smart Cash loan, but qualify for one, are sent an SMS with their loan limit.';
            InitValue = true;
        }
        field(71; "Loan Offer Interval (Days)"; Integer)
        {
            Caption = 'Loan Offer Interval (Days)';
            ToolTip = 'Specifies how many days apart the loan offer SMS run. A member is not sent another offer within this many days.';
            InitValue = 5;
            MinValue = 1;
        }
        field(72; "Loan Offer Start Time"; Time)
        {
            Caption = 'Loan Offer Start Time';
            ToolTip = 'Specifies the time of day the loan offer SMS are sent. A catch-up does not send them before this time.';
        }
        field(73; "Loan Offer SMS Text"; Text[250])
        {
            Caption = 'Loan Offer SMS Text';
            ToolTip = 'Specifies the SMS sent to qualifying members. %1 is replaced by the member''s Smart Cash loan limit, for example 20,000.';
        }
        field(75; "Last Loan Offer Run Date"; Date)
        {
            Caption = 'Last Loan Offer Run Date';
            Editable = false;
        }
        field(76; "Last Loan Offer Run At"; DateTime)
        {
            Caption = 'Last Loan Offer Run At';
            Editable = false;
        }
        field(77; "Last Loan Offer Run By"; Code[50])
        {
            Caption = 'Last Loan Offer Run By';
            Editable = false;
        }
        field(78; "Loan Offer Running Since"; DateTime)
        {
            Caption = 'Loan Offer Running Since';
            Editable = false;
        }
        field(79; "Loan Offer Job Queue Entry ID"; Guid)
        {
            Caption = 'Loan Offer Job Queue Entry ID';
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Primary Key")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        if "Lifecycle Start Time" = 0T then
            "Lifecycle Start Time" := 003000T;
        if "Reminder Start Time" = 0T then
            "Reminder Start Time" := 080000T;
        InitLoanOfferDefaults();
    end;

    procedure GetSetup()
    begin
        if not Get() then begin
            Init();
            Insert(true);
        end;
    end;

    /// <summary>
    /// Fills in the loan offer defaults on a setup created before the loan offer fields existed.
    /// Returns true when something was filled in.
    /// </summary>
    procedure InitLoanOfferDefaults(): Boolean
    var
        Changed: Boolean;
    begin
        if "Loan Offer Start Time" = 0T then begin
            "Loan Offer Start Time" := 100000T;
            Changed := true;
        end;
        if "Loan Offer Interval (Days)" <= 0 then begin
            "Loan Offer Interval (Days)" := 5;
            Changed := true;
        end;
        if "Loan Offer SMS Text" = '' then begin
            "Loan Offer SMS Text" := DefaultLoanOfferSmsTxt;
            Changed := true;
        end;
        exit(Changed);
    end;

    var
        DefaultLoanOfferSmsTxt: Label 'Dear Customer, your Smartcash loan limit of Ksh. %1 iko ready to support you when unexpected expenses arise. Changamka and borrow today then repay within 30 days.', Comment = '%1 = loan limit';
}
