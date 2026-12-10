report 50808 "Smart Cash Loan Offer SMS"
{
    ApplicationArea = All;
    Caption = 'Smart Cash Loan Offer SMS';
    UsageCategory = Tasks;
    ProcessingOnly = true;

    dataset
    {
        dataitem(Member; Member)
        {
            DataItemTableView = sorting("No.") where(Status = const(Active));
            RequestFilterFields = "No.";

            trigger OnPreDataItem()
            begin
                SetFilter("Mobile Phone No", '<>%1', '');
            end;

            trigger OnAfterGetRecord()
            var
                BlacklistedLoan: Record Loans;
                LimitAmount: Decimal;
                MessageTxt: Text;
            begin
                CheckedCount += 1;

                if HasRunningSmartCashLoan("No.") then begin
                    RunningLoanCount += 1;
                    CurrReport.Skip();
                end;
                if SmartCashMgt.IsFacilityBlacklisted("No.", ProductCode, Today(), BlacklistedLoan) then begin
                    NotQualifiedCount += 1;
                    CurrReport.Skip();
                end;
                if OfferedRecently("No.") then begin
                    AlreadyOfferedCount += 1;
                    CurrReport.Skip();
                end;

                // The limit is worked out in its own transaction, which is then rolled back.
                Commit();
                LimitProbe.SetMember("No.", ProductCode);
                if LimitProbe.Run() then;
                LimitAmount := Round(LimitProbe.GetLimit(), 1, '<');
                if LimitAmount <= 0 then begin
                    NotQualifiedCount += 1;
                    CurrReport.Skip();
                end;

                MessageTxt := StrSubstNo(OfferText, Format(LimitAmount, 0, '<Integer Thousand>'));
                SmsNotification.CreateSmsNotif(Enum::NotifSourceType::"Smart Cash Loan Offer",
                    "Mobile Phone No", CopyStr(MessageTxt, 1, 250), ProductCode, "No.", false);
                SentCount += 1;
            end;
        }
    }

    requestpage
    {
        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(IntervalDaysField; IntervalDays)
                    {
                        ApplicationArea = All;
                        Caption = 'Skip Members Offered in the Last (Days)';
                        ToolTip = 'Specifies that members sent a loan offer SMS in this many days, today included, are not sent another. Scheduled runs use the interval on the Smart Cash Lifecycle Setup page.';
                        MinValue = 0;
                    }
                }
            }
        }
    }

    trigger OnInitReport()
    begin
        Setup.GetSetup();
        if Setup.InitLoanOfferDefaults() then;
        IntervalDays := Setup."Loan Offer Interval (Days)";
    end;

    trigger OnPreReport()
    begin
        Setup.GetSetup();
        if Setup.InitLoanOfferDefaults() then;
        OfferText := Setup."Loan Offer SMS Text";
        if StrPos(OfferText, '%1') = 0 then
            Error(NoPlaceholderErr);
        // Scheduled (job queue) runs always use the interval from the setup.
        if not GuiAllowed() then
            IntervalDays := Setup."Loan Offer Interval (Days)";
        ProductCode := SmartCashMgt.SmartCashProductCode();
    end;

    trigger OnPostReport()
    begin
        if GuiAllowed() then
            Message(DoneMsg, SentCount, CheckedCount, RunningLoanCount, AlreadyOfferedCount, NotQualifiedCount);
    end;

    var
        Setup: Record "Smart Cash Lifecycle Setup";
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        SmsNotification: Codeunit "SMS Notification";
        LimitProbe: Codeunit "Smart Cash Limit Probe";
        ProductCode: Code[20];
        OfferText: Text;
        IntervalDays: Integer;
        CheckedCount: Integer;
        SentCount: Integer;
        RunningLoanCount: Integer;
        AlreadyOfferedCount: Integer;
        NotQualifiedCount: Integer;
        NoPlaceholderErr: Label 'The Loan Offer SMS Text on the Smart Cash Lifecycle Setup page must contain %1 where the member''s loan limit goes.', Locked = false;
        DoneMsg: Label 'Loan offer SMS queued: %1.\Members checked: %2. Smart Cash loan running: %3. Offered recently: %4. Do not qualify: %5.', Comment = '%1..%5 = counts';

    local procedure HasRunningSmartCashLoan(MemberNo: Code[20]): Boolean
    var
        Loan: Record Loans;
    begin
        Loan.SetRange("Account No.", MemberNo);
        Loan.SetRange("Product Type", ProductCode);
        Loan.SetRange("Approval Status", Loan."Approval Status"::Posted);
        Loan.SetAutoCalcFields("Outstanding Balance");
        if Loan.FindSet() then
            repeat
                if Loan."Outstanding Balance" > 0 then
                    exit(true);
            until Loan.Next() = 0;
        exit(false);
    end;

    local procedure OfferedRecently(MemberNo: Code[20]): Boolean
    var
        Sms: Record "SMS Notification";
    begin
        if IntervalDays <= 0 then
            exit(false);
        Sms.SetRange(Source, Sms.Source::"Smart Cash Loan Offer");
        Sms.SetRange("Account No", MemberNo);
        Sms.SetFilter("Date Entered", '>%1', Today() - IntervalDays);
        exit(not Sms.IsEmpty());
    end;
}
