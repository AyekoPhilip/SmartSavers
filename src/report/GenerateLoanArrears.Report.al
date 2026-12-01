report 50222 "Generate Loan Arrears"
{
    ApplicationArea = All;
    Caption = 'Generate Loan Arrears';
    UsageCategory = ReportsAndAnalysis;
    ProcessingOnly = false;
    ShowPrintStatus = false;
    PreviewMode = PrintLayout;
    UseRequestPage = true;
    RDLCLayout = './src/report_layout/GenerateLoanArrears.rdl';

    dataset
    {
        dataitem(LoansCategorization; Loans)
        {
            RequestFilterFields = "No.", "Account No.", "Product Type", "Disbursement Date", "Employer Code";
            // Only issued loans: non-issued loans used to be printed with stale, uncalculated values.
            DataItemTableView = where("Disbursement Date" = filter(<> ''), Installments = filter(<> 0),
                                      "Repayment Start Date" = filter(<> ''), "Application Date" = filter(<> ''),
                                      "Loan Status" = const(Issued));

            column(No; "No.") { }
            column(AccountNo; "Account No.") { }
            column(Account_Name; "Account Name") { }
            column(ProductType; "Product Type") { }
            column(Product_Description; "Product Description") { }
            column(DisbursementDate; "Disbursement Date") { }
            column(RepaymentStartDate; "Repayment Start Date") { }
            column(ApprovedAmount; "Approved Amount") { }
            column(Installments; Installments) { }
            column(InterestRate; "Interest Rate") { }
            column(ExpectedDateofCompletion; PLoans."Expected Date of Completion") { }
            // Calculated values come from what was just computed, not from the stale dataitem record.
            column(DefaultedDays; DefaultedDays) { }
            column(DaysInArrears; DaysInArrears) { }
            column(LoanAge; "Loan Age") { }
            column(AmountInArrears; AmountInArrears) { }
            column(ExpectedRepayment; "Expected Repayment") { }
            column(Sasra_Category; PLoans."Sasra Category") { }
            column(EmployerCode; EmployerCode) { }
            // FlowFields below are evaluated with the Date Filter set in OnPreDataItem (as at cutoff).
            column(Outstanding_Interest; "Outstanding Interest") { }
            column(Outstanding_Principal; "Outstanding Principal") { }
            column(Outstanding_Balance; "Outstanding Balance") { }
            column(Outstanding_Insurance; "Outstanding Insurance") { }
            column(Repayment; Repayment) { }
            column(LoanPrinc; LoanPrinc) { }

            trigger OnPreDataItem()
            begin
                if Cutoffdate = 0D then
                    Cutoffdate := Today;

                // Makes the Outstanding_* columns reflect the cutoff date, not today.
                LoansCategorization.SetRange("Date Filter", 0D, Cutoffdate);
            end;

            trigger OnAfterGetRecord()
            begin
                fnInitialize();
                EmployerCode := "Employer Code";

                if not PLoans.Get("No.") then
                    CurrReport.Skip();
                PLoans.SetRange("Date Filter", 0D, Cutoffdate);

                // Table view already guarantees Repayment Start Date and Application Date are set.
               // PLoans.Validate("Disbursement Date");
              //  PLoans.Modify();

                if PLoans."Product Type" = 'DIVADV' then begin
                    PLoans."Repayment Start Date" := 20270401D;
                    PLoans."Expected Date of Completion" := 20270531D;
                    PLoans.Modify(true);
                end;

                if PLoans."Interest Rate" <> 0 then begin
                    CredMngt.fncreateRepayschedule(false, PLoans."No.", 0);
                    // Re-read in case the schedule routine touched the loan; avoids
                    // "record has been changed by another user" on the Modify below.
                    PLoans.Get(PLoans."No.");
                end;

                PLoans.CalcFields("Outstanding Balance", "Average Payment", "Outstanding Principal", "Schedule Principal Payment");

                // DIVADV (dividend advance) is ALWAYS Performing, regardless of balance, maturity or arrears.
                // Handled first so nothing below (arrears bands, maturity => Loss) can ever reclassify it.
                if PLoans."Product Type" = 'DIVADV' then begin
                    PLoans."Sasra Category" := PLoans."Sasra Category"::Performing;
                    PLoans."Days in Arrears" := 0;
                    PLoans."Amount in Arrears" := 0;
                    PLoans.Modify();
                    if PLoans."Outstanding Balance" = 0 then
                        CurrReport.Skip();
                    exit;
                end;

                // Fully repaid: nothing to classify or print.
                if PLoans."Outstanding Balance" = 0 then
                    CurrReport.Skip();

                // Overpaid (credit balance): previously unreachable code, so these loans were never updated.
                if PLoans."Outstanding Balance" < 0 then begin
                    PLoans."Sasra Category" := PLoans."Sasra Category"::Performing;
                    PLoans."Days in Arrears" := 0;
                    PLoans."Amount in Arrears" := 0;
                    PLoans.Modify();
                    exit;
                end;

                TotalAmtPaid := PLoans."Approved Amount" - PLoans."Outstanding Principal";
                TotalExpRepayment := Round(PLoans."Schedule Principal Payment", 1, '=');
                AmountInArrears := TotalExpRepayment - TotalAmtPaid;
                if AmountInArrears < 0 then
                    AmountInArrears := 0; // prepaid loans are not in arrears

                // Guard against division by zero (runtime error stopped the whole run before).
                if PLoans."Average Payment" <> 0 then
                    DaysArrears := Round(AmountInArrears / PLoans."Average Payment" * 30, 1, '=');
                if DaysArrears < 0 then
                    DaysArrears := 0;

                case true of
                    DaysArrears <= 30:
                        PLoans."Sasra Category" := PLoans."Sasra Category"::Performing;
                    DaysArrears <= 90:
                        PLoans."Sasra Category" := PLoans."Sasra Category"::Watch;
                    DaysArrears <= 180:
                        PLoans."Sasra Category" := PLoans."Sasra Category"::Substandard;
                    DaysArrears <= 360:
                        PLoans."Sasra Category" := PLoans."Sasra Category"::Doubtful;
                    else
                        PLoans."Sasra Category" := PLoans."Sasra Category"::loss;
                end;

                // Matured but not cleared => Loss, whole balance in arrears.
                if (PLoans."Product Type" <> 'SMARTCASH') and
                   (PLoans."Product Type" <> 'DIVADV') and
                   (PLoans."Expected Date of Completion" <> 0D) and
                   (PLoans."Expected Date of Completion" <= Cutoffdate)
                then begin
                    PLoans."Sasra Category" := PLoans."Sasra Category"::loss;
                    AmountInArrears := PLoans."Outstanding Balance"; // was the uncalculated dataitem field (always 0)
                end;

                DaysInArrears := DaysArrears; // store days, not instalments-in-arrears
                DefaultedDays := DaysArrears;

                PLoans."Days in Arrears" := DaysInArrears;
                PLoans."Amount in Arrears" := AmountInArrears;
                PLoans.Modify(); // single write per loan
            end;
        }
    }

    requestpage
    {
        layout
        {
            area(content)
            {
                group(GroupName)
                {
                    field(Cutoffdate; Cutoffdate)
                    {
                        Caption = 'Cutoff Date';
                        ApplicationArea = All;
                    }
                    // NOTE: the two options below are not wired to any logic yet.
                    field(SendNotification; SendNotification)
                    {
                        Caption = 'Send Notification';
                        ApplicationArea = All;
                    }
                    field(MarkAccountAsDefaulter; MarkAccountAsDefaulter)
                    {
                        Caption = 'Mark Account As Defaulter';
                        ApplicationArea = All;
                    }
                }
            }
        }
    }

    var
        PLoans: Record Loans;
        CredMngt: Codeunit "Credit Mgmt.";
        Cutoffdate: Date;
        SendNotification: Boolean;
        MarkAccountAsDefaulter: Boolean;
        EmployerCode: Text[150];
        AmountInArrears: Decimal;
        TotalExpRepayment: Decimal;
        TotalAmtPaid: Decimal;
        DaysArrears: Decimal;
        DaysInArrears: Decimal;
        DefaultedDays: Decimal;
        LoanPrinc: Decimal;

    procedure fnInitialize()
    begin
        EmployerCode := '';
        AmountInArrears := 0;
        TotalExpRepayment := 0;
        TotalAmtPaid := 0;
        DaysArrears := 0;
        DaysInArrears := 0;
        DefaultedDays := 0;
        LoanPrinc := 0;
    end;
}
