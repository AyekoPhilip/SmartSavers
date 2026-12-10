/// <summary>
/// SASRA insider lending and performance return, as at a date.
/// A. Loans granted to insiders in the month of the As At date (up to that date).
/// B. Insider loans granted before that month with a balance as at the As At date.
/// C. Loans of other members guaranteed by an insider (the Sacco Societies Act bars insiders from guaranteeing).
/// Insiders are members of a Member Category marked Insider, plus members whose Associated Member No. is an insider.
/// Balances, deposits and arrears are all worked out as at the As At date; nothing is written to the database.
/// </summary>
report 50202 "Insider Lending Return"
{
    ApplicationArea = All;
    Caption = 'Insider Lending Return';
    UsageCategory = ReportsAndAnalysis;
    RDLCLayout = './src/report_layout/InsiderLendingReturn.rdl';

    dataset
    {
        // One row carrying the header and the summary, first in the dataset so the layout can read it with First().
        dataitem(Summary; Integer)
        {
            DataItemTableView = sorting(Number) where(Number = const(1));

            column(CompanyName; CompanyProperty.DisplayName())
            { }
            column(AsAtDateText; Format(AsAtDate, 0, '<Day,2>/<Month,2>/<Year4>'))
            { }
            column(MonthStartText; Format(MonthStart, 0, '<Day,2>/<Month,2>/<Year4>'))
            { }
            column(InsiderSourceNote; InsiderSourceNote)
            { }
            column(InsiderCount; InsiderCount)
            { }
            column(TotalInsiderBalance; TotalInsiderBalance)
            { }
            column(TotalLoanBook; TotalLoanBook)
            { }
            column(PctOfLoanBook; PctOfLoanBook)
            { }
            column(CoreCapital; CoreCapital)
            { }
            column(PctOfCoreCapital; PctOfCoreCapital)
            { }
            column(InsiderLimitPct; InsiderLimitPct)
            { }
            column(LimitStatus; LimitStatus)
            { }
            column(UnsecuredCount; UnsecuredCount)
            { }
            column(UnderSecuredCount; UnderSecuredCount)
            { }
            column(NonPerformingCount; NonPerformingCount)
            { }
            column(NonPerformingBalance; NonPerformingBalance)
            { }
            column(RateBelowMinCount; RateBelowMinCount)
            { }
            column(InsiderGuaranteeCount; InsiderGuaranteeCount)
            { }
        }
        dataitem(Line; Integer)
        {
            DataItemTableView = sorting(Number);

            column(SectionNo; TempBuffer."Section No.")
            { }
            column(SectionCaption; TempBuffer."Section Caption")
            { }
            column(MemberNo; TempBuffer."Member No.")
            { }
            column(MemberName; TempBuffer."Member Name")
            { }
            column(Position; TempBuffer.Position)
            { }
            column(Relationship; TempBuffer.Relationship)
            { }
            column(LoanNo; TempBuffer."Loan No.")
            { }
            column(ProductDescription; TempBuffer."Product Description")
            { }
            column(InterestRate; TempBuffer."Interest Rate")
            { }
            column(ApprovedAmount; TempBuffer."Approved Amount")
            { }
            column(DisbursementDateText; Format(TempBuffer."Disbursement Date", 0, '<Day,2>/<Month,2>/<Year4>'))
            { }
            column(Installments; TempBuffer.Installments)
            { }
            column(OutstandingBalance; TempBuffer."Outstanding Balance")
            { }
            column(AmountInArrears; TempBuffer."Amount in Arrears")
            { }
            column(DaysInArrears; TempBuffer."Days in Arrears")
            { }
            column(Classification; Format(TempBuffer.Classification))
            { }
            column(Deposits; TempBuffer.Deposits)
            { }
            column(SecurityType; TempBuffer."Security Type")
            { }
            column(SecurityValue; TempBuffer."Security Value")
            { }
            column(SecurityShortfall; TempBuffer."Security Shortfall")
            { }
            column(Exceptions; TempBuffer.Exceptions)
            { }
            column(GuarantorMemberNo; TempBuffer."Guarantor Member No.")
            { }
            column(GuarantorName; TempBuffer."Guarantor Name")
            { }
            column(GuarantorPosition; TempBuffer."Guarantor Position")
            { }
            column(AmountGuaranteed; TempBuffer."Amount Guaranteed")
            { }

            trigger OnPreDataItem()
            begin
                TempBuffer.SetCurrentKey("Section No.", "Member No.", "Loan No.");
                SetRange(Number, 1, TempBuffer.Count());
            end;

            trigger OnAfterGetRecord()
            begin
                if Number = 1 then
                    TempBuffer.FindSet()
                else
                    TempBuffer.Next();
            end;
        }
    }

    requestpage
    {
        SaveValues = true;

        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(AsAtDateField; AsAtDate)
                    {
                        ApplicationArea = All;
                        Caption = 'As At';
                        ToolTip = 'Balances, deposits and arrears are as at this date. New loans are those disbursed from the first of this month up to this date.';
                    }
                    field(CoreCapitalField; CoreCapital)
                    {
                        ApplicationArea = All;
                        Caption = 'Core Capital';
                        ToolTip = 'Core capital as at the As At date, used to express insider lending as a percentage of core capital.';
                    }
                    field(InsiderLimitPctField; InsiderLimitPct)
                    {
                        ApplicationArea = All;
                        Caption = 'Insider Lending Limit (% of Core Capital)';
                        ToolTip = 'The limit prescribed by SASRA or by the board policy. Leave at 0 to skip the limit check.';
                    }
                }
            }
        }
    }

    trigger OnPreReport()
    begin
        if AsAtDate = 0D then
            Error('Enter the As At date.');
        MonthStart := CalcDate('<-CM>', AsAtDate);

        LoadInsiders();
        AddInsiderLoans();
        AddLoansGuaranteedByInsiders();
        CalcSummary();
    end;

    var
        TempBuffer: Record "Insider Lending Buffer" temporary;
        InsiderPosition: Dictionary of [Code[20], Text[80]];
        InsiderRelationship: Dictionary of [Code[20], Text[50]];
        AsAtDate: Date;
        MonthStart: Date;
        CoreCapital: Decimal;
        InsiderLimitPct: Decimal;
        InsiderSourceNote: Text[250];
        InsiderCount: Integer;
        TotalInsiderBalance: Decimal;
        TotalLoanBook: Decimal;
        PctOfLoanBook: Decimal;
        PctOfCoreCapital: Decimal;
        LimitStatus: Text[100];
        UnsecuredCount: Integer;
        UnderSecuredCount: Integer;
        NonPerformingCount: Integer;
        NonPerformingBalance: Decimal;
        RateBelowMinCount: Integer;
        InsiderGuaranteeCount: Integer;
        NextEntryNo: Integer;
        DefaultInsiderCategoriesTxt: Label 'STAFF|DIRECTOR|BOARD', Locked = true;

    local procedure LoadInsiders()
    var
        MemberCategory: Record "Member Category";
        Member: Record Member;
        CategoryFilter: Text;
        Position: Text[80];
        AssociateOf: Code[20];
    begin
        // Insider categories come from setup (Member Category > Insider). Until that is set up,
        // fall back to the categories the old report used, and say so on the return.
        MemberCategory.SetRange(Insider, true);
        if MemberCategory.FindSet() then begin
            repeat
                if CategoryFilter <> '' then
                    CategoryFilter += '|';
                CategoryFilter += MemberCategory."No.";
            until MemberCategory.Next() = 0;
            InsiderSourceNote := CopyStr('Insider categories (setup): ' + CategoryFilter, 1, MaxStrLen(InsiderSourceNote));
        end else begin
            CategoryFilter := DefaultInsiderCategoriesTxt;
            InsiderSourceNote := CopyStr('No Member Category is marked Insider; default categories used: ' + CategoryFilter, 1, MaxStrLen(InsiderSourceNote));
        end;

        Member.SetFilter("Member Category", CategoryFilter);
        if Member.FindSet() then
            repeat
                Position := Member.Designation;
                if Position = '' then
                    Position := Member."Member Category";
                InsiderPosition.Set(Member."No.", Position);
                InsiderRelationship.Set(Member."No.", 'Insider');
            until Member.Next() = 0;

        // Associates: members linked to an insider through Associated Member No.
        Member.Reset();
        Member.SetFilter("Associated Member No.", '<>%1', '');
        if Member.FindSet() then
            repeat
                AssociateOf := Member."Associated Member No.";
                if InsiderRelationship.ContainsKey(AssociateOf) and not InsiderRelationship.ContainsKey(Member."No.") then begin
                    InsiderPosition.Set(Member."No.", CopyStr('Associate of ' + AssociateOf, 1, 80));
                    InsiderRelationship.Set(Member."No.", 'Associate');
                end;
            until Member.Next() = 0;

        InsiderCount := InsiderRelationship.Count();
    end;

    local procedure AddInsiderLoans()
    var
        Loan: Record Loans;
        Member: Record Member;
        MemberNo: Code[20];
        Balance: Decimal;
        SectionNo: Integer;
    begin
        foreach MemberNo in InsiderRelationship.Keys() do begin
            Loan.Reset();
            Loan.SetRange("Account No.", MemberNo);
            Loan.SetFilter("Disbursement Date", '<>%1&..%2', 0D, AsAtDate);
            if Loan.FindSet() then
                repeat
                    Balance := LoanBalanceAsAt(Loan, false);
                    SectionNo := 0;
                    if Loan."Disbursement Date" >= MonthStart then
                        SectionNo := 1 // every loan granted in the month, even if already repaid
                    else
                        if Balance > 0 then
                            SectionNo := 2;
                    if SectionNo <> 0 then begin
                        if not Member.Get(MemberNo) then
                            Member.Init();
                        AddLoanLine(SectionNo, Loan, Member, Balance);
                    end;
                until Loan.Next() = 0;
        end;
    end;

    local procedure AddLoanLine(SectionNo: Integer; Loan: Record Loans; Member: Record Member; Balance: Decimal)
    var
        Product: Record "Product Factory";
        Principal: Decimal;
        Arrears: Decimal;
        DaysInArrears: Integer;
        SecurityType: Text[50];
        SecurityValue: Decimal;
        Exceptions: Text;
    begin
        Principal := LoanBalanceAsAt(Loan, true);
        CalcArrearsAsAt(Loan, Principal, Balance, Arrears, DaysInArrears);
        GetSecurity(Loan."No.", SecurityType, SecurityValue);

        NextEntryNo += 1;
        TempBuffer.Init();
        TempBuffer."Entry No." := NextEntryNo;
        TempBuffer."Section No." := SectionNo;
        TempBuffer."Section Caption" := SectionCaption(SectionNo);
        TempBuffer."Member No." := Member."No.";
        if TempBuffer."Member No." = '' then
            TempBuffer."Member No." := Loan."Account No.";
        TempBuffer."Member Name" := Loan."Account Name";
        TempBuffer.Position := InsiderPosition.Get(TempBuffer."Member No.");
        TempBuffer.Relationship := InsiderRelationship.Get(TempBuffer."Member No.");
        TempBuffer."Loan No." := Loan."No.";
        TempBuffer."Product Description" := Loan."Product Description";
        TempBuffer."Interest Rate" := Loan."Interest Rate";
        TempBuffer."Approved Amount" := Loan."Approved Amount";
        TempBuffer."Disbursement Date" := Loan."Disbursement Date";
        TempBuffer.Installments := Loan.Installments;
        TempBuffer."Outstanding Balance" := Balance;
        TempBuffer."Amount in Arrears" := Arrears;
        TempBuffer."Days in Arrears" := DaysInArrears;
        TempBuffer.Classification := Classify(Balance, Arrears, DaysInArrears);
        TempBuffer.Deposits := DepositsAsAt(TempBuffer."Member No.");
        TempBuffer."Security Type" := SecurityType;
        TempBuffer."Security Value" := SecurityValue;
        if (Balance > SecurityValue) and (Balance > 0) then
            TempBuffer."Security Shortfall" := Balance - SecurityValue;

        // Exceptions an auditor or SASRA would query.
        if Balance > 0 then begin
            if SecurityValue = 0 then begin
                AddException(Exceptions, 'UNSECURED');
                UnsecuredCount += 1;
            end else
                if TempBuffer."Security Shortfall" > 0 then begin
                    AddException(Exceptions, 'UNDER-SECURED');
                    UnderSecuredCount += 1;
                end;
            if TempBuffer.Classification in [TempBuffer.Classification::Substandard,
                TempBuffer.Classification::Doubtfull, TempBuffer.Classification::Loss]
            then begin
                AddException(Exceptions, 'NON-PERFORMING');
                NonPerformingCount += 1;
                NonPerformingBalance += Balance;
            end;
        end;
        if Product.Get(Loan."Product Type") then
            if (Product."Interest Rate (Min.)" > 0) and (Loan."Interest Rate" < Product."Interest Rate (Min.)") then begin
                AddException(Exceptions, 'RATE BELOW PRODUCT MIN');
                RateBelowMinCount += 1;
            end;
        TempBuffer.Exceptions := CopyStr(Exceptions, 1, MaxStrLen(TempBuffer.Exceptions));
        TempBuffer.Insert();

        TotalInsiderBalance += Balance;
    end;

    local procedure AddLoansGuaranteedByInsiders()
    var
        Guarantor: Record "Guarantor & Security Posted";
        Loan: Record Loans;
        MemberNo: Code[20];
        Balance: Decimal;
    begin
        foreach MemberNo in InsiderRelationship.Keys() do begin
            Guarantor.Reset();
            Guarantor.SetRange("Member No.", MemberNo);
            Guarantor.SetRange("Security Type", Guarantor."Security Type"::Guarantor);
            Guarantor.SetRange(Substituted, false);
            if Guarantor.FindSet() then
                repeat
                    // An insider securing their own loan with their own deposits is not guaranteeing another person.
                    if Loan.Get(Guarantor."Loan No.") then
                        if Loan."Account No." <> MemberNo then begin
                            Balance := LoanBalanceAsAt(Loan, false);
                            if Balance > 0 then begin
                                NextEntryNo += 1;
                                TempBuffer.Init();
                                TempBuffer."Entry No." := NextEntryNo;
                                TempBuffer."Section No." := 3;
                                TempBuffer."Section Caption" := SectionCaption(3);
                                TempBuffer."Member No." := Loan."Account No.";
                                TempBuffer."Member Name" := Loan."Account Name";
                                TempBuffer."Loan No." := Loan."No.";
                                TempBuffer."Product Description" := Loan."Product Description";
                                TempBuffer."Outstanding Balance" := Balance;
                                TempBuffer."Guarantor Member No." := MemberNo;
                                TempBuffer."Guarantor Name" := Guarantor.Name;
                                TempBuffer."Guarantor Position" := InsiderPosition.Get(MemberNo);
                                TempBuffer."Amount Guaranteed" := Guarantor."Amount Guaranteed";
                                TempBuffer.Insert();
                                InsiderGuaranteeCount += 1;
                            end;
                        end;
                until Guarantor.Next() = 0;
        end;
    end;

    local procedure CalcSummary()
    var
        Loan: Record Loans;
    begin
        // Whole loan book as at the date, from the loan accounts' own ledger entries.
        Loan.SetFilter("Disbursement Date", '<>%1&..%2', 0D, AsAtDate);
        Loan.SetFilter("Loan Account", '<>%1', '');
        if Loan.FindSet() then
            repeat
                TotalLoanBook += LoanBalanceAsAt(Loan, false);
            until Loan.Next() = 0;

        if TotalLoanBook <> 0 then
            PctOfLoanBook := Round(TotalInsiderBalance / TotalLoanBook * 100, 0.01);
        if CoreCapital <> 0 then
            PctOfCoreCapital := Round(TotalInsiderBalance / CoreCapital * 100, 0.01);

        case true of
            (CoreCapital = 0) or (InsiderLimitPct = 0):
                LimitStatus := 'Not checked (enter core capital and limit %)';
            PctOfCoreCapital > InsiderLimitPct:
                LimitStatus := 'LIMIT EXCEEDED';
            else
                LimitStatus := 'Within limit';
        end;
    end;

    /// <summary>
    /// Loan balance (or principal only) as at the As At date, from the loan account's ledger.
    /// Filters on the loan account as well as the loan no.: other accounts' entries can carry the loan no.
    /// (e.g. the deposit side of a deposit recovery) and must not be netted into the loan balance.
    /// </summary>
    local procedure LoanBalanceAsAt(Loan: Record Loans; PrincipalOnly: Boolean): Decimal
    var
        DtldCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
    begin
        if Loan."Loan Account" = '' then
            exit(0);
        DtldCustLedgEntry.SetRange("Customer No.", Loan."Loan Account");
        DtldCustLedgEntry.SetRange("Loan No.", Loan."No.");
        DtldCustLedgEntry.SetRange("Entry Type", DtldCustLedgEntry."Entry Type"::"Initial Entry");
        DtldCustLedgEntry.SetRange("Posting Date", 0D, AsAtDate);
        if PrincipalOnly then
            DtldCustLedgEntry.SetFilter("Transaction Type", '%1|%2',
                DtldCustLedgEntry."Transaction Type"::Loan, DtldCustLedgEntry."Transaction Type"::Repayment);
        DtldCustLedgEntry.CalcSums("Amount (LCY)");
        exit(DtldCustLedgEntry."Amount (LCY)");
    end;

    /// <summary>
    /// Arrears as at the As At date from the repayment schedule: the principal still owed above the
    /// scheduled balance after the last instalment due by that date. Past the final instalment the whole
    /// balance is in arrears. Days in arrears = instalments missed x 30, or days since the final instalment.
    /// </summary>
    local procedure CalcArrearsAsAt(Loan: Record Loans; Principal: Decimal; Balance: Decimal; var Arrears: Decimal; var DaysInArrears: Integer)
    var
        Schedule: Record "Repayment Schedule";
        LastSchedule: Record "Repayment Schedule";
        Instalment: Decimal;
    begin
        Arrears := 0;
        DaysInArrears := 0;
        if Balance <= 0 then
            exit;

        Schedule.SetRange("No.", Loan."No.");
        LastSchedule.SetRange("No.", Loan."No.");
        if not LastSchedule.FindLast() then
            exit; // no schedule: arrears cannot be measured
        Schedule.SetRange("Repayment Date", 0D, AsAtDate);
        if not Schedule.FindLast() then
            exit; // no instalment due yet

        if LastSchedule."Repayment Date" <= AsAtDate then begin
            Arrears := Balance;
            DaysInArrears := AsAtDate - LastSchedule."Repayment Date";
            if DaysInArrears < 1 then
                DaysInArrears := 1;
            exit;
        end;

        Arrears := Principal - Schedule."Loan Balance";
        if Arrears <= 0 then begin
            Arrears := 0;
            exit;
        end;
        Instalment := Schedule."Monthly Repayment";
        if Instalment <= 0 then
            Instalment := Loan.Repayment;
        if Instalment > 0 then
            DaysInArrears := Round(Arrears / Instalment, 1, '>') * 30
        else
            DaysInArrears := 1;
    end;

    // Same bands as the system's loan categorization (Report Execute Mngt.).
    local procedure Classify(Balance: Decimal; Arrears: Decimal; DaysInArrears: Integer): Enum "LoanPerformanceIndicator"
    begin
        if Balance <= 0 then
            exit(Enum::"LoanPerformanceIndicator"::"Closed Account");
        if Arrears <= 0 then
            exit(Enum::"LoanPerformanceIndicator"::Performing);
        case DaysInArrears of
            0 .. 30:
                exit(Enum::"LoanPerformanceIndicator"::Watch);
            31 .. 180:
                exit(Enum::"LoanPerformanceIndicator"::Substandard);
            181 .. 365:
                exit(Enum::"LoanPerformanceIndicator"::Doubtfull);
            else
                exit(Enum::"LoanPerformanceIndicator"::Loss);
        end;
    end;

    local procedure GetSecurity(LoanNo: Code[20]; var SecurityType: Text[50]; var SecurityValue: Decimal)
    var
        Security: Record "Guarantor & Security Posted";
        GuarantorValue: Decimal;
        CollateralValue: Decimal;
        LienValue: Decimal;
    begin
        SecurityType := '';
        SecurityValue := 0;
        Security.SetRange("Loan No.", LoanNo);
        Security.SetRange(Substituted, false);
        if Security.FindSet() then
            repeat
                case Security."Security Type" of
                    Security."Security Type"::Guarantor:
                        GuarantorValue += Security."Amount Guaranteed";
                    Security."Security Type"::Collateral:
                        CollateralValue += Security."Collateral Value";
                    Security."Security Type"::Lien:
                        LienValue += Security."Amount Guaranteed";
                end;
            until Security.Next() = 0;

        if GuarantorValue <> 0 then
            AddSecurityType(SecurityType, 'Guarantors');
        if CollateralValue <> 0 then
            AddSecurityType(SecurityType, 'Collateral');
        if LienValue <> 0 then
            AddSecurityType(SecurityType, 'Lien');
        if SecurityType = '' then
            SecurityType := 'None';
        SecurityValue := GuarantorValue + CollateralValue + LienValue;
    end;

    local procedure DepositsAsAt(MemberNo: Code[20]): Decimal
    var
        AccountCredit: Record "Account Credit";
        Total: Decimal;
    begin
        AccountCredit.SetRange("Member No.", MemberNo);
        AccountCredit.SetRange("Account Category", AccountCredit."Account Category"::"Shares Deposit");
        AccountCredit.SetRange("Date Filter", 0D, AsAtDate);
        if AccountCredit.FindSet() then
            repeat
                AccountCredit.CalcFields("Balance (LCY)");
                Total += AccountCredit."Balance (LCY)";
            until AccountCredit.Next() = 0;
        exit(Total);
    end;

    local procedure SectionCaption(SectionNo: Integer): Text[100]
    begin
        case SectionNo of
            1:
                exit('A. NEW LOAN(S) GRANTED ' + Format(MonthStart, 0, '<Day,2>/<Month,2>/<Year4>') + ' - ' + Format(AsAtDate, 0, '<Day,2>/<Month,2>/<Year4>'));
            2:
                exit('B. OTHER OUTSTANDING LOAN(S) PREVIOUSLY GRANTED');
            3:
                exit('C. LOANS TO OTHER MEMBERS GUARANTEED BY INSIDERS');
        end;
    end;

    local procedure AddSecurityType(var SecurityType: Text[50]; NewType: Text)
    begin
        if SecurityType <> '' then
            SecurityType += ' + ';
        SecurityType += NewType;
    end;

    local procedure AddException(var Exceptions: Text; NewException: Text)
    begin
        if Exceptions <> '' then
            Exceptions += '; ';
        Exceptions += NewException;
    end;
}
