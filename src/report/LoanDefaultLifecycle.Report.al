report 50802 "Loan Default Lifecycle"
{
    ApplicationArea = All;
    Caption = 'Loan Default Lifecycle';
    UsageCategory = Tasks;
    ProcessingOnly = true;

    dataset
    {
        dataitem(Loan; Loans)
        {
            RequestFilterFields = "No.", "Account No.";

            trigger OnPreDataItem()
            begin
                Loan.SetRange("Date Filter", 0D, PostingDate);
                Loan.SetRange("Loan Status", Loan."Loan Status"::Issued);
                // The default lifecycle applies to Smart Cash only.
                Loan.SetRange("Product Type", SmartCashMgt.SmartCashProductCode());
            end;

            trigger OnAfterGetRecord()
            var
                Product: Record "Product Factory";
                RecoveryDeposit: Record "Account Credit";
                PrincipalBalance: Decimal;
                InterestAmount: Decimal;
                PenaltyAmount: Decimal;
                RecoveryAmount: Decimal;
                LoanRecovered: Decimal;
                RecoveryDueDate: Date;
                RecoveryIsDue: Boolean;
            begin
                CalcFields("Outstanding Principal", "Outstanding Balance", "Outstanding Bill");
                if "Outstanding Balance" <= 0 then
                    CurrReport.Skip();

                // The arrears clock starts from the loan's last repayment date. For a loan
                // with no repayment entry, use its disbursement date.
                ArrearsStartDate := SmartCashMgt.GetArrearsStartDate(Loan);
                if ArrearsStartDate = 0D then
                    CurrReport.Skip();

                if "Rollover Date" = 0D then
                    if PostingDate >= SmartCashMgt.GetRolloverDueDate(Loan) then begin
                        PrincipalBalance := "Outstanding Principal";
                        if PrincipalBalance < 0 then
                            PrincipalBalance := 0;
                        InterestAmount := Round(PrincipalBalance * "Interest Rate" / 1200,
                            GLSetup."Amount Rounding Precision");
                        if InterestAmount > 0 then begin
                            Product.Get("Product Type");
                            Product.TestField("Interest Account (G/L)");
                            AddJournalLine(Enum::"Gen. Journal Account Type"::Customer,
                                "Loan Account", InterestAmount, Enum::"Gen. Journal Account Type"::"G/L Account",
                                Product."Interest Account (G/L)", Enum::LoanTransactionType::"Interest Due",
                                StrSubstNo('30 day rollover interest - %1', "No."));
                        end;
                        "Rollover Date" := PostingDate;
                        "Interest Due Date" := CalcDate('<30D>', PostingDate);
                        Modify(true);
                        RolloverCount += 1;
                    end;

                if ("Penalty Applied Date" = 0D) and (PostingDate >= CalcDate('<60D>', ArrearsStartDate)) then begin
                    Product.Get("Product Type");
                    Product.TestField("Penalty Paid Account");
                    PenaltyAmount := Round("Outstanding Balance" * PenaltyPercent / 100,
                        GLSetup."Amount Rounding Precision");
                    if PenaltyAmount > 0 then
                        AddJournalLine(Enum::"Gen. Journal Account Type"::Customer,
                            "Loan Account", PenaltyAmount, Enum::"Gen. Journal Account Type"::"G/L Account",
                            Product."Penalty Paid Account", Enum::LoanTransactionType::"Penalty Due",
                            StrSubstNo('Default penalty - %1', "No."));
                    "Penalty Applied Date" := PostingDate;
                    "Default Date" := PostingDate;
                    "Facility Blacklist Until" := CalcDate('<90D>', PostingDate);
                    Modify(true);
                    DefaultCount += 1;
                    if PenaltyAmount > 0 then
                        TotalPenalty += PenaltyAmount;
                end;

                // Recover arrears from the member's active share deposit account once the
                // 60 day post-penalty period has elapsed.
                // AL evaluates every operand of "and", so a CalcDate guarded only by "<> 0D" in the
                // same condition still runs on a blank date. Work the date out once, safely (0D = no penalty yet).
                RecoveryDueDate := SmartCashMgt.GetRecoveryDueDate(Loan);
                RecoveryIsDue := false;
                if RecoveryDueDate <> 0D then
                    RecoveryIsDue := PostingDate >= RecoveryDueDate;

                if RecoveryIsDue and ("Facility Blacklist Until" = 0D) then
                    if "Default Date" <> 0D then
                        "Facility Blacklist Until" := CalcDate('<90D>', "Default Date")
                    else
                        "Facility Blacklist Until" := CalcDate('<90D>', "Penalty Applied Date");

                if RecoveryIsDue and not RecoveryAlreadyPosted("No.") then begin
                    CalcFields("Outstanding Balance");
                    RecoveryAmount := "Outstanding Balance";
                    RecoveryDeposit.SetRange("Member No.", "Account No.");
                    RecoveryDeposit.SetRange("Account Category", RecoveryDeposit."Account Category"::"Shares Deposit");
                    RecoveryDeposit.SetRange(Status, RecoveryDeposit.Status::Active);
                    RecoveryDeposit.SetFilter("Balance (LCY)", '>0');
                    if RecoveryDeposit.FindSet() then
                        repeat
                            RecoveryDeposit.CalcFields("Balance (LCY)");
                            if RecoveryAmount > 0 then begin
                                if RecoveryDeposit."Balance (LCY)" < RecoveryAmount then
                                    DepositRecovery := RecoveryDeposit."Balance (LCY)"
                                else
                                    DepositRecovery := RecoveryAmount;
                                // Deposit (Account Credit) accounts post to the customer ledger.
                                AddJournalLine(Enum::"Gen. Journal Account Type"::Customer,
                                    "Loan Account", -DepositRecovery,
                                    Enum::"Gen. Journal Account Type"::Customer, RecoveryDeposit."No.",
                                    Enum::LoanTransactionType::Repayment, StrSubstNo('Deposit recovery - %1', "No."));
                                RecoveryAmount -= DepositRecovery;
                                TotalRecovered += DepositRecovery;
                                LoanRecovered += DepositRecovery;
                            end;
                        until RecoveryDeposit.Next() = 0;
                    if LoanRecovered > 0 then
                        RecoveryCount += 1;
                end;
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
                    field(PostingDate; PostingDate)
                    {
                        ApplicationArea = All;
                        Caption = 'As-at / Posting Date';
                    }
                    field(PenaltyPercent; PenaltyPercent)
                    {
                        ApplicationArea = All;
                        Caption = 'Default Penalty %';
                    }
                    field(ProcessingAction; ProcessingAction)
                    {
                        ApplicationArea = All;
                        Caption = 'Processing Action';
                        ToolTip = 'Choose to post the generated journal or leave it in the configured Bills batch for review.';
                    }
                }
            }
        }
    }

    trigger OnInitReport()
    begin
        // Keep values given through SetScheduledRun (OnInitReport runs after it).
        if PostingDate = 0D then
            PostingDate := WorkDate();
        if PenaltyPercent = 0 then
            PenaltyPercent := 20;
    end;

    trigger OnPreReport()
    var
        UserTemplate: Record "Banking User Template";
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        // Scheduled (job queue) runs always process as at today, never a saved request-page date.
        if not GuiAllowed() then
            PostingDate := Today();
        if PenaltyPercent = 0 then
            PenaltyPercent := 20;
        if PostingDate = 0D then
            Error('Enter an as-at / posting date.');
        if PenaltyPercent <= 0 then
            Error('Default penalty percentage must be greater than zero.');
        GLSetup.Get();
        GLSetup.TestField("Amount Rounding Precision");
        // Scheduled and catch-up runs post through the service account's template (see SetScheduledRun),
        // so they never clear the Bills batch of the staff member whose session triggered them.
        if TemplateUserId = '' then
            TemplateUserId := CopyStr(UserId(), 1, MaxStrLen(TemplateUserId));
        UserTemplate.SetRange("Account ID", TemplateUserId);
        UserTemplate.SetRange("Account Type", UserTemplate."Account Type"::"Automated Posting");
        if not UserTemplate.FindFirst() then
            Error('No automated posting setup exists for user %1.', TemplateUserId);
        UserTemplate.TestField("Bills Template");
        UserTemplate.TestField("Bills Batch");
        JournalTemplate := UserTemplate."Bills Template";
        JournalBatch := UserTemplate."Bills Batch";
        GenJournalTemplate.Get(JournalTemplate);
        GenJournalTemplate.TestField(Recurring, false);
        GenJournalBatch.Get(JournalTemplate, JournalBatch);
        GenJournalLine.LockTable();
        GenJournalLine.SetRange("Journal Template Name", JournalTemplate);
        GenJournalLine.SetRange("Journal Batch Name", JournalBatch);
        GenJournalLine.DeleteAll(true);
        LineNo := 0;
    end;

    trigger OnPostReport()
    var
        GenJnlPostBatch: Codeunit "Gen. Jnl.-Post Batch";
    begin
        if GenJournalLine.FindFirst() then begin
            if ProcessingAction = ProcessingAction::Post then begin
                GenJnlPostBatch.SetSuppressCommit(true);
                GenJnlPostBatch.Run(GenJournalLine);
            end else begin
                if GuiAllowed() then
                    Message('Journal created for review in batch %1/%2. Rollovers: %3; defaults/penalties: %4; recovery accounts processed: %5; penalty total: %6; recovered: %7.',
                        JournalTemplate, JournalBatch, RolloverCount, DefaultCount, RecoveryCount, TotalPenalty, TotalRecovered);
                exit;
            end;
        end else begin
            if GuiAllowed() then
                Message('No lifecycle journal lines were generated.');
            exit;
        end;
        if GuiAllowed() then
            Message('Loan lifecycle processing complete. Rollovers: %1; defaults/penalties: %2; recovery accounts processed: %3; penalty total: %4; recovered: %5.',
                RolloverCount, DefaultCount, RecoveryCount, TotalPenalty, TotalRecovered);
    end;

    var
        GLSetup: Record "General Ledger Setup";
        GenJournalLine: Record "Gen. Journal Line";
        JournalPost: Codeunit "Journal Post Mngt.";
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        PostingDate: Date;
        ArrearsStartDate: Date;
        JournalTemplate: Code[10];
        JournalBatch: Code[10];
        PenaltyPercent: Decimal;
        ProcessingAction: Option Post,CreateJournalForReview;
        DepositRecovery: Decimal;
        LineNo: Integer;
        RolloverCount: Integer;
        DefaultCount: Integer;
        RecoveryCount: Integer;
        TotalPenalty: Decimal;
        TotalRecovered: Decimal;
        TemplateUserId: Code[50];

    /// <summary>
    /// Options for an unattended run (job queue or catch-up), used with UseRequestPage(false).
    /// NewTemplateUserId is the user whose "Automated Posting" Banking User Template supplies the Bills batch.
    /// </summary>
    procedure SetScheduledRun(NewTemplateUserId: Code[50]; NewPenaltyPercent: Decimal; PostJournal: Boolean)
    begin
        TemplateUserId := NewTemplateUserId;
        PenaltyPercent := NewPenaltyPercent;
        PostingDate := Today();
        if PostJournal then
            ProcessingAction := ProcessingAction::Post
        else
            ProcessingAction := ProcessingAction::CreateJournalForReview;
    end;

    local procedure AddJournalLine(AccountType: Enum "Gen. Journal Account Type"; AccountNo: Code[20]; Amount: Decimal; BalAccountType: Enum "Gen. Journal Account Type"; BalAccountNo: Code[20]; TransactionType: Enum "LoanTransactionType"; Description: Text[100])
    begin
        LineNo += 10000;
        JournalPost.PostJournal(JournalTemplate, JournalBatch, LineNo,
            AccountType, Format(PostingDate, 0, '<Year4><Month,2><Day,2>'), Description,
            Amount, AccountNo, PostingDate, BalAccountType, BalAccountNo,
            Loan."Account No.", Loan."Global Dimension 1 Code", Loan."Global Dimension 2 Code",
            TransactionType, Loan."No.", Loan."Group Code", '',
            Enum::"Gen. Journal Document Type"::" ", Loan."Currency Code",
            Enum::"Gen. Journal Document Type"::" ");
    end;

    local procedure RecoveryAlreadyPosted(LoanNo: Code[20]): Boolean
    var
        CustLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustLedgerEntry.SetRange("Loan No.", LoanNo);
        CustLedgerEntry.SetRange("Posting Date", PostingDate);
        CustLedgerEntry.SetRange("Transaction Type", CustLedgerEntry."Transaction Type"::Repayment);
        CustLedgerEntry.SetRange(Reversed, false);
        CustLedgerEntry.SetFilter(Description, 'Deposit recovery*');
        exit(not CustLedgerEntry.IsEmpty());
    end;
}
