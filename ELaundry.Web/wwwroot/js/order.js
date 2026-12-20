var addresses = [];
var items = [];
var selectedAddress = "";
var totalItems = 0;
$(document).ready(function () {

    $('#paymentCallbackModal').modal({
        backdrop: 'static',
        keyboard: false
    });
    $('#categoriesTabs .nav-link:first').addClass('active');
    $('#categoriesTabsContent .tab-pane:first').addClass('show active');

    $('#searchInput').on('input', function () {
        var searchTerm = $(this).val().toLowerCase();

        // Iterate through each item and filter based on the search term
        $('.card-dvbody').each(function () {
            var cardBody = $(this);

            // Hide/show items based on the search term
            cardBody.find('.mb-3').each(function () {
                var itemText = $(this).text().toLowerCase();
                if (itemText.includes(searchTerm)) {
                    $(this).show();
                } else {
                    $(this).hide();
                }
            });

            // Show the card-body if any matching items are found
            cardBody.closest('.card').toggle(cardBody.find('.mb-3:visible').length > 0);
        });
    });

    $('.btn-reset').on('click', function () {
        items = [];
        $("#summary").html("Your selected items will be shown here.");
        $('.input_product_count').val("");
        $('#searchInput').val("");
        $('#lblgrandTotal').html("-");
        $('#lblItemCount').html(items.length);
    });

    $('.modal-close').on('click', function () {
        var id = $(this).data("id");
        $('#' + id).modal('hide');
    });
    totalItems = 0;

    var _currStep = sessionStorage.getItem("currStep");
    var _currOrderId = sessionStorage.getItem("InPGOrder");
    if (parseInt(_currStep) <= 3 && _currOrderId != undefined) {

        getOrderDetails(_currOrderId);

        if (parseInt(_currStep) == 2) {
            $('#b_step1').removeClass('bg-info').removeClass("text-dark")
                .addClass("bg-success");
            $('#b_step1 p').removeClass('text-dark').addClass("text-light");
            $('#b_step2').removeClass("bg-warning").addClass("bg-info");

            $('#menuTab1').removeClass("show");
            $('#menuTab2').click();
            $('#btnProceed').fadeOut();
            $('#btnContinue').fadeIn();
        }
        else if (parseInt(_currStep) == 3) {

           // addresses = [] = @(Html.Raw(addressList));

            var _address = addresses.filter(a => a.Id == sessionStorage.getItem('selectedAddress'))[0];

            $('#dvconfAddress').html(
                `<p><span class='text-muted'>Pickup and Delivery Address:</span><br>
                                        ${_address.Street}, ${_address.City} - ${_address.State} <br>
                                        Pincode: ${_address.Pincode}<br>
                                        Contact Number: @(user?.PhoneNumber ?? "")
                                        </p><br>
                                        <p class="alert alert-info">Expected date of Delivery: Approx 5-7 days after successful order.</p>`
            );

            $('#b_step1').removeClass('bg-info').removeClass("text-dark")
                .addClass("bg-success");
            $('#b_step1 p').removeClass('text-dark').addClass("text-light");
            $('#b_step2').removeClass("bg-warning").addClass("bg-info");

            $('#menuTab1').removeClass("show");
            $('#btnProceed').fadeOut();
            $('#btnContinue').fadeOut();


            $('#menuTab3').click();
            $('#lblAmounttoPay').html($('#lblgrandTotal').text());
            sessionStorage.setItem("currStep", "3");

            $('#b_step2').removeClass('bg-info').removeClass("text-dark")
                .addClass("bg-success");
            $('#b_step2 p').removeClass('text-dark').addClass("text-light");
            $('#b_step3').removeClass("bg-warning").addClass("bg-info");

            $('#btnProceed').fadeOut();
            $('#btnContinue').fadeOut();
            $('#rzp-button1').fadeIn();
            getOrderDetails(_currOrderId);
        }
    }

    var _count = 0;

    $('#btnAddAddressModal').on('click', function () {
        $('#addressModal').modal('show');
    });

    $('.input_product_count').on('change', function () {
        var total = 0;
        totalItems = 0;
        var id = $(this).prop("id");
        $('#lbl_' + id).html($(this).val());
        var amount = $(this).data("amount");
        var itemCount = parseInt($(this).val());
        // $('#lblPrice_' + id).html(parseInt($(this).val()) * parseInt(amount) + " Rs.");

        var _itemcount = items.filter(a => a.key == id).length;

        if (_itemcount == 0) {
            items.push({
                key: id,
                name: $(this).data("name"),
                amount: amount,
                itemCount: itemCount,
                totalAmount: amount * itemCount,
                orderId: sessionStorage.getItem("InPGOrder")
            });
        }
        else {
            items = $.grep(items, function (obj) {

                return obj.key !== id;
            });

            if (itemCount != NaN && itemCount != 0) {
                items.push({
                    key: id,
                    name: $(this).data("name"),
                    amount: amount,
                    itemCount: itemCount,
                    totalAmount: amount * itemCount,
                    orderId: sessionStorage.getItem("InPGOrder")
                });
            }

        }
        $("#summary").html("");
        var _span = ``
        items.forEach(function (item) {
            $("#summary").append(`<span> ${item.name} X ${item.itemCount}: <span class="float-end price">${item.totalAmount} Rs. </span></span><br />`);
            total += item.totalAmount;
            totalItems += item.itemCount;

        });

        $('#lblItemCount').html(totalItems);
        $('#lblgrandTotal').html(total + 3 + 100 + " Rs.");
    });

    $('#btnProceed').on('click', function () {

        var _data = [] = items;
        if (totalItems == 0) {
            toastr.error("Please select an item to proceed.");
            return false;
        }
        $('#main').fadeOut(); $('#loader').fadeIn();
        $.ajax({
            url: '/Order/Create?handler=NewOrder',
            type: 'POST',
            contentType: "application/json",
            dataType: 'json',
            async: true,
            data: JSON.stringify(_data),
            headers: {
                RequestVerificationToken:
                    $('input:hidden[name="__RequestVerificationToken"]').val()
            },
            success: function (result) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                if (result) {
                    sessionStorage.setItem("InPGOrder", result.orderId);
                    sessionStorage.setItem("currStep", "2");
                    $('#b_step1').removeClass('bg-info').removeClass("text-dark")
                        .addClass("bg-success");
                    $('#b_step1 p').removeClass('text-dark').addClass("text-light");
                    $('#b_step2').removeClass("bg-warning").addClass("bg-info");
                    $('#menuTab1').removeClass("show");
                    $('#menuTab2').click();
                    $('#btnProceed').fadeOut();
                    $('#btnContinue').fadeIn();
                }
            },
            error: function (xhr, status, error) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                console.error("Error:", error);
                // console.log("Status:", status);
                // console.log("Response Text:", xhr.responseText);
            }
        })
    });



    $('#btnAddAddress').on('click', function () {
        if ($('#txtAdd1').val().trim().length == 0) {
            toastr.error("Address line 1 is mandatory!");
            return false;
        }
        if ($('#txtAdd2').val().trim().length == 0) {
            toastr.error("Address line 2 is mandatory!");
            return false;
        }
        if ($('#txtpincode').val().trim().length == 0) {
            toastr.error("Pincode is mandatory!");
            return false;
        }
        if ($('#selState').val() == "-1") {
            toastr.error("State is mandatory!");
            return false;
        }
        if ($('#selCountry').val() == "-1") {
            toastr.error("Country is mandatory!");
            return false;
        }
        var _data = {
            street: $('#txtAdd1').val().trim(),
            city: $('#txtAdd2').val().trim(),
            state: $('#selState').val().trim(),
            pincode: $('#txtpincode').val().trim(),
            countryCode: $('#selCountry').val().trim()
        };
        $('#main').fadeOut(); $('#loader').fadeIn();
        $.ajax({
            url: '/Order/Create?handler=AddAddress',
            type: 'POST',
            contentType: "application/json",
            dataType: 'json',
            async: true,
            headers: {
                RequestVerificationToken:
                    $('input:hidden[name="__RequestVerificationToken"]').val()
            },
            data: JSON.stringify(_data),
            success: function (result) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                // console.log(result);
                $('#addressModal').modal('hide');
                window.location.reload();

            },
            error: function (xhr, status, error) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                console.error("Error:", error);
                // console.log("Status:", status);
                // console.log("Response Text:", xhr.responseText);
            }
        });

    });

    $('.address-select').on('click', function () {
        var addressId = $(this).data("id");
        $('.address-select').removeClass("border border-success").removeClass("shadow shadow-md");
        $(this).addClass("border border-success").addClass("shadow shadow-md");
        $('.address-select p').removeClass("text-light").addClass("text-dark");
        $(this).first("p").removeClass("text-dark").addClass("text-light");
        sessionStorage.setItem("selectedAddress", addressId);
        selectedAddress = addressId;
    });

    $('#btnContinue').on('click', function () {

       // addresses = [] = @(Html.Raw(addressList));
        if (addresses.length == 0) {
            toastr.error("Please add address to continue.");
            return false;
        }
        else if (selectedAddress == "" || selectedAddress == null) {
            toastr.error("Please select an address to continue.");
            return false;
        }
        $('#menuTab1').removeClass("show");
        $('#menuTab3').click();

        //$('#dvStep2').fadeOut();
        //$('#dvStep3').fadeIn();
        $('#lblAmounttoPay').html($('#lblgrandTotal').text());
        sessionStorage.setItem("currStep", "3");

        $('#b_step2').removeClass('bg-info').removeClass("text-dark")
            .addClass("bg-success");
        $('#b_step2 p').removeClass('text-dark').addClass("text-light");
        $('#b_step3').removeClass("bg-warning").addClass("bg-info");

        $('#btnProceed').fadeOut();
        $('#btnContinue').fadeOut();
        $('#dvPay').fadeIn();
        $('#main').fadeOut(); $('#loader').fadeIn();
        $.ajax({
            url: '/Order/Create?handler=UpdateOrderStatus', // &OrderId=' + _currOrderId,
            type: 'POST',
            contentType: "application/json",
            dataType: 'json',
            headers: {
                RequestVerificationToken:
                    $('input:hidden[name="__RequestVerificationToken"]').val()
            },
            data: JSON.stringify({ orderId: sessionStorage.getItem("InPGOrder"), addressId: sessionStorage.getItem("selectedAddress") }),
            success: function (result) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                // window.location.reload();
            },
            error: function (xhr, status, error) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                console.error("Error:", error);
                // console.log("Status:", status);
                // console.log("Response Text:", xhr.responseText);
            }
        });
        window.location.reload();
    });


    $('#rzp-button1').on('click', function (e) {
        $('#main').fadeOut(); $('#loader').fadeIn();
        $.ajax({
            url: '/Order/Create?handler=CreatePayment', // &OrderId=' + _currOrderId,
            type: 'POST',
            contentType: "application/json",
            dataType: 'json',
            headers: {
                RequestVerificationToken:
                    $('input:hidden[name="__RequestVerificationToken"]').val()
            },
            async: true,
            data: JSON.stringify({ orderId: sessionStorage.getItem("InPGOrder"), amount: $('#lblgrandTotal').text().replace("Rs.", "").replace(" ", "") }),
            success: function (result) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                var options = {
                    "key": result.key,
                    "amount": result.orderAmount, // Amount is in currency subunits. Default currency is INR. Hence, 50000 refers to 50000 paise
                    "currency": result.currency,
                    "name": "eLaundry Sewa", //your business name
                    "description": "Online Laundry Service",
                    "image": getBaseUrl() + '/img/logo.png',
                    "order_id": result.orderId, //This is a sample Order ID. Pass the `id` obtained in the response of Step 1
                    "callback_url": getBaseUrl(),// + "/PaymentCallback?orderId="+sessionStorage.getItem("InPGOrder"),
                    "prefill": { //We recommend using the prefill parameter to auto-fill customer's contact information especially their phone number
                        "name": "@(user?.FirstName) @(user?.LastName)", //your customer's name
                        "email": "@(user?.Email)",
                        "contact": "@(user?.PhoneNumber)" //Provide the customer's phone number for better conversion rates
                    },
                    config: {
                        display: {
                            blocks: {
                                banks: {
                                    name: 'Most Used Methods',
                                    instruments: [
                                        {
                                            method: 'upi',
                                            wallets: ['freecharge']
                                        },
                                        {
                                            method: 'upi'
                                        },
                                    ],
                                },
                            },
                            sequence: ['block.banks'],
                            preferences: {
                                show_default_blocks: true,
                            },
                        },
                    },
                    "notes": {
                        "address": "Webportal-eLaundry Sewa, Gangtok"
                    },
                    "theme": {
                        "color": "#3399cc"
                    }
                };
                options.handler = function (response) {

                    if (response != undefined && response != null) {
                        var _data = {
                            razorPayOrderId: response.razorpay_order_id,
                            razorPayPaymentId: response.razorpay_payment_id,
                            razorPaySignature: response.razorpay_signature,
                            orderId: sessionStorage.getItem("InPGOrder"),
                            isSuccess: true
                        }
                        $('#main').fadeOut(); $('#loader').fadeIn();
                        $.ajax({
                            url: '/Order/Create?handler=PaymentCallback',
                            type: 'POST',
                            contentType: "application/json",
                            dataType: 'json',
                            async: true,
                            data: JSON.stringify(_data),
                            headers: {
                                RequestVerificationToken:
                                    $('input:hidden[name="__RequestVerificationToken"]').val()
                            },
                            success: function (result) {
                                $('#main').fadeIn(); $('#loader').fadeOut();

                                if (result) {
                                    if (result.statusCode != undefined && result.statusCode == "400") {
                                        
                                        // check for Razor Payment status
                                        checkRazorPayStatus(_data);
                                        $('#paymentCallbackModal').modal('show');
                                        $('#payment-failure').fadeIn();
                                        $('.txtOrderId').html(_data.orderId);
                                    }
                                    else {
                                        checkRazorPayStatus(_data); // remove this
                                        sessionStorage.clear();
                                        $('#paymentCallbackModal').modal('show');
                                        $('#payment-callback').fadeIn();
                                        $('.txtOrderId').html(_data.orderId);
                                        // window.location.href="/";
                                    }
                                }
                            },
                            error: function (xhr, status, error) {
                                $('#main').fadeIn(); $('#loader').fadeOut();
                                console.error("Error:", error);
                                // console.log("Status:", status);
                                // console.log("Response Text:", xhr.responseText);
                            }
                        })

                    }
                };
                var rzp1 = new Razorpay(options);
                rzp1.open();
                rzp1.on('payment.failed', function (response) {
                    $('#main').fadeOut(); $('#loader').fadeIn();
                    var _data = {
                        orderId: sessionStorage.getItem("InPGOrder"),
                        code: response.error.code,
                        paymentFailureDescription: response.error.description,
                        paymentSource: response.error.source,
                        paymentFailureStep: response.error.step,
                        paymentFailureReason: response.error.reason,
                        razorPayOrderId: response.error.metadata.order_id,
                        razorPayPaymentId: response.error.metadata.payment_id,
                        isSuccess: false
                    }
                    $.ajax({
                        url: '/Order/Create?handler=PaymentCallback',
                        type: 'POST',
                        contentType: "application/json",
                        dataType: 'json',
                        async: true,
                        data: JSON.stringify(_data),
                        headers: {
                            RequestVerificationToken:
                                $('input:hidden[name="__RequestVerificationToken"]').val()
                        },
                        success: function (result) {
                            $('#main').fadeIn(); $('#loader').fadeOut();
                        },
                        error: function (xhr, status, error) {
                            $('#main').fadeIn(); $('#loader').fadeOut();
                            console.error("Error:", error);
                            // console.log("Status:", status);
                            // console.log("Response Text:", xhr.responseText);
                        }
                    });

                });
                e.preventDefault();

                $('#main').fadeIn(); $('#loader').fadeOut();
            },
            error: function (xhr, status, error) {
                $('#main').fadeIn(); $('#loader').fadeOut();
                console.error("Error:", error);
                // console.log("Status:", status);
                // console.log("Response Text:", xhr.responseText);
            }
        });



    });
});

function checkRazorPayStatus(data) {
    $('#main').fadeOut(); $('#loader').fadeIn();
    $.ajax({
        url: '/Order/Create?handler=checkRazorPaymentStatus',
        type: 'POST',
        contentType: "application/json",
        dataType: 'json',
        async: true,
        data: JSON.stringify(data),
        headers: {
            RequestVerificationToken:
                $('input:hidden[name="__RequestVerificationToken"]').val()
        },
        success: function (result) {
            $('#main').fadeIn(); $('#loader').fadeOut();
        },
        error: function (xhr, status, error) {
            $('#loader').fadeOut();
            console.error("Error:", error);
            // console.log("Status:", status);
            // console.log("Response Text:", xhr.responseText);
        }

    });
}

function getOrderDetails(orderId) {

    items = [];
    $('#main').fadeOut(); $('#loader').fadeIn();
    $.ajax({
        url: '/Order/Create?handler=GetOrderDetails&OrderId=' + orderId,
        type: 'GET',
        contentType: "application/json",
        dataType: 'json',
        success: function (result) {
            
            var _orderId = result.data.Id;
            $('#loader').fadeOut();
            $("#summary").html("");
            var _span = ``;
            // console.log(result.data);
            var itemsNames = [] = result.itemsNames;
            $('#lblgrandTotal').html(result.data.Amount + " Rs.");
            $('#lblItemCount').html(result.data.Items.length);
            items = [];
            $.each(result.data.Items, function (index, item) {
                $('#' + item.ItemType).val(item.ItemCount);
                var _itemname = itemsNames.filter(a => a.Key == item.ItemType)[0].Value;
                items.push({
                    key: item.ItemType,
                    name: _itemname,
                    amount: item.ItemPrice,
                    itemCount: item.ItemCount,
                    totalAmount: item.ItemPrice * item.ItemCount,
                    orderId: _orderId
                });
            });
            sessionStorage.setItem("InPGOrder", result.data.Id);
            totalItems = items.length;
            items.forEach(function (item) {
                $("#summary").append(`<span> ${item.name} X ${item.itemCount}: <span class="float-end price">${item.totalAmount} Rs.</span></span><br />`);
            });
        },
        error: function (xhr, status, error) {
            $('#loader').fadeOut();
            console.error("Error:", error);
            // console.log("Status:", status);
            // console.log("Response Text:", xhr.responseText);
        }

    });
}

function getBaseUrl() {
    var getUrl = window.location;
    var baseurl = getUrl.origin; //or

    return baseurl;
}

function goBack(index) {
    if (index == 1) {
        sessionStorage.setItem("currStep", 2);
        window.location.reload();
    }
    else {
        sessionStorage.setItem("currStep", 1);
        window.location.reload();
    }

}
function activeTab(tab) {
    $('.nav-tabs a[href="#' + tab + '"]').tab('show');
};